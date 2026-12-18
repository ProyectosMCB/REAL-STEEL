// Conexion a Supabase.
// Pega aqui tu Project URL y tu Publishable key (sb_publishable_...).
// La publishable key SI puede ir en GitHub. La secret key y la contrasena de la base NUNCA.
import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm'

const SUPABASE_URL = 'https://flfqtiambmgpqdirapbi.supabase.co'
const SUPABASE_KEY = 'sb_publishable_0n5ZfKg3Vc8gV7zpalpoug_Q9AR_xbn'

export const supabase = createClient(SUPABASE_URL, SUPABASE_KEY)
