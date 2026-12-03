import { useCallback, useEffect, useMemo, useState } from "react";
import createContextHook from "@nkzw/create-context-hook";
import { supabase } from "@/lib/supabase";

export type SubscriptionTier = 'free' | 'premium' | 'premium_plus' | 'family' | 'pro';

export interface User {
  id: string;
  email: string;
  name: string;
  createdAt: string;
  subscriptionTier: SubscriptionTier;
  subscriptionExpiry?: string;
}

const mapProfile = (profile: any): User => ({
  id: profile.id,
  email: profile.email,
  name: profile.name || '',
  createdAt: profile.created_at,
  subscriptionTier: (profile.subscription_tier as SubscriptionTier) || 'free',
  subscriptionExpiry: profile.subscription_expiry ?? undefined,
});

export const [AuthProvider, useAuth] = createContextHook(() => {
  const [currentUser, setCurrentUser] = useState<User | null>(null);
  const [isLoading, setIsLoading] = useState(true);

  // Fetch profile from Supabase. Le palier d'abonnement est la propriété du
  // serveur (webhook RevenueCat → edge function) : le client ne l'écrit plus.
  // Les colonnes de facturation sont d'ailleurs refusées aux clients par les
  // privilèges colonnes (voir migration 20261127_profiles_revoke_billing_insert).
  const loadProfile = async (userId: string, _email: string): Promise<User | null> => {
    const { data, error } = await supabase
      .from('profiles')
      .select('*')
      .eq('id', userId)
      .single();

    if (error || !data) return null;
    return mapProfile(data);
  };

  // Listen to Supabase auth state changes.
  // M9 (red-team 2026-11-27) : ne JAMAIS await des appels Supabase DANS le
  // callback onAuthStateChange — piège connu de blocage (le callback garde le
  // verrou interne de supabase-js ; les requêtes dedans peuvent débloquer en
  // deadlock). Le travail est déporté hors du callback via setTimeout.
  useEffect(() => {
    const { data: { subscription } } = supabase.auth.onAuthStateChange(
      (event, session) => {
        setTimeout(async () => {
          if (event === 'SIGNED_OUT') {
            setCurrentUser(null);
            setIsLoading(false);
            return;
          }

          if (session?.user) {
            const user = await loadProfile(session.user.id, session.user.email!);
            setCurrentUser(user);
          } else {
            setCurrentUser(null);
          }
          setIsLoading(false);
        }, 0);
      }
    );

    // Initial session check with timeout fallback
    const initSession = async () => {
      try {
        const timeout = new Promise<never>((_, reject) =>
          setTimeout(() => reject(new Error('Session timeout')), 10000)
        );

        const sessionPromise = supabase.auth.getSession();
        const { data: { session } } = await Promise.race([sessionPromise, timeout]);

        if (session?.user) {
          const user = await loadProfile(session.user.id, session.user.email!);
          setCurrentUser(user);
        }
      } catch (error) {
        // Network or timeout error — treat as not authenticated
        if (__DEV__) console.log('[Auth] Init session error (treating as logged out):', error);
        setCurrentUser(null);
      } finally {
        setIsLoading(false);
      }
    };

    void initSession();

    return () => subscription.unsubscribe();
  }, []);

  const signup = useCallback(async (
    email: string,
    password: string,
    name: string
  ): Promise<{ success: boolean; error?: string }> => {
    try {
      const normalizedEmail = email.trim().toLowerCase();
      const normalizedName = name.trim();

      const emailRegex = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
      if (!emailRegex.test(normalizedEmail)) {
        return { success: false, error: "Adresse email invalide" };
      }

      if (!normalizedName) {
        return { success: false, error: "Le nom est requis" };
      }

      const { data, error } = await supabase.auth.signUp({
        email: normalizedEmail,
        password,
        options: {
          data: { name: normalizedName },
          // Skip email confirmation for demo
          emailRedirectTo: undefined,
        },
      });

      if (error) {
        if (error.message.includes('already registered')) {
          return { success: false, error: "Cette adresse email existe déjà" };
        }
        return { success: false, error: error.message };
      }

      if (!data.user) {
        return { success: false, error: "Erreur lors de l'inscription" };
      }

      // Repli si le trigger `on_auth_user_created` n'a pas créé la ligne :
      // n'écrit QUE les colonnes autorisées aux clients (id, email, name) —
      // les colonnes de facturation sont réservées au serveur (webhook
      // RevenueCat / edge function). `ignoreDuplicates` = ON CONFLICT DO
      // NOTHING, donc aucun privilège UPDATE requis quand le trigger a déjà
      // créé le profil.
      let retries = 3;
      let profileCreated = false;
      while (retries > 0 && !profileCreated) {
        try {
          const { error: upsertError } = await supabase
            .from('profiles')
            .upsert(
              {
                id: data.user.id,
                email: normalizedEmail,
                name: normalizedName,
              },
              { onConflict: 'id', ignoreDuplicates: true }
            );
          if (!upsertError) {
            profileCreated = true;
          } else {
            retries--;
            if (retries > 0) await new Promise((r) => setTimeout(r, 1000));
          }
        } catch {
          retries--;
          if (retries > 0) await new Promise((r) => setTimeout(r, 1000));
        }
      }

      return { success: true };
    } catch (error) {
      if (__DEV__) console.error("Error signing up:", error);
      return { success: false, error: "Erreur lors de l'inscription" };
    }
  }, []);

  const login = useCallback(async (
    email: string,
    password: string
  ): Promise<{ success: boolean; error?: string }> => {
    try {
      const normalizedEmail = email.trim().toLowerCase();
      const { error } = await supabase.auth.signInWithPassword({ email: normalizedEmail, password });

      if (error) {
        if (error.message.includes('Invalid login credentials')) {
          return { success: false, error: "Email ou mot de passe incorrect" };
        }
        if (error.message.includes('Email not confirmed')) {
          return { success: false, error: "Veuillez confirmer votre email" };
        }
        return { success: false, error: error.message };
      }

      return { success: true };
    } catch (error) {
      if (__DEV__) console.error("Error logging in:", error);
      return { success: false, error: "Erreur lors de la connexion" };
    }
  }, []);

  const logout = useCallback(async () => {
    try {
      await supabase.auth.signOut();
      setCurrentUser(null);
    } catch (error) {
      if (__DEV__) console.error("Error logging out:", error);
    }
  }, []);

  const deleteAccount = useCallback(async (): Promise<{ success: boolean; error?: string }> => {
    try {
      if (!currentUser) return { success: false, error: "Aucun utilisateur connecté" };

      // Delete profile first (cascades from auth.users)
      await supabase.from('profiles').delete().eq('id', currentUser.id);
      // Sign out (actual auth.users deletion requires service_role server-side)
      await supabase.auth.signOut();
      setCurrentUser(null);
      return { success: true };
    } catch (error) {
      if (__DEV__) console.error("Error deleting account:", error);
      return { success: false, error: "Erreur lors de la suppression du compte" };
    }
  }, [currentUser]);

  const getRegisteredEmails = useCallback(async (): Promise<string[]> => {
    // Not exposable with anon key + RLS — return empty
    return [];
  }, []);

  const getUserByEmail = useCallback(async (
    email: string
  ): Promise<{ name: string; password: string } | null> => {
    // Passwords are not accessible via Supabase Auth — return null
    return null;
  }, []);

  const updateSubscription = useCallback(async (
    tier: SubscriptionTier,
    customExpiry?: number
  ) => {
    try {
      if (!currentUser) return;

      const expiry = customExpiry
        ? new Date(customExpiry).toISOString()
        : tier !== 'free'
          ? new Date(Date.now() + 365 * 24 * 60 * 60 * 1000).toISOString()
          : null;

      // Le palier d'abonnement est écrit côté serveur uniquement (webhook
      // RevenueCat → edge function, rôle service). Le client met seulement à
      // jour son état local pour un rendu immédiat ; le serveur reste la
      // source de vérité au prochain chargement de profil. Écrire ces
      // colonnes ici serait de toute façon refusé par les privilèges colonnes.
      if (__DEV__) {
        console.warn('[Auth] Local tier state only — persistence is server-owned (RevenueCat webhook)');
      }

      setCurrentUser((prev) =>
        prev ? { ...prev, subscriptionTier: tier, subscriptionExpiry: expiry ?? undefined } : null
      );
    } catch (error) {
      if (__DEV__) console.error("Error updating subscription:", error);
    }
  }, [currentUser]);

  return useMemo(() => ({
    currentUser,
    isLoading,
    isAuthenticated: !!currentUser,
    signup,
    login,
    logout,
    getRegisteredEmails,
    getUserByEmail,
    updateSubscription,
    deleteAccount,
  }), [currentUser, isLoading, signup, login, logout, getRegisteredEmails, getUserByEmail, updateSubscription, deleteAccount]);
});
