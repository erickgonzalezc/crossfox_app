// Textos legales que el atleta acepta (F1-08). Borrador para revisión legal
// antes del piloto: no reemplaza el criterio de un abogado.
//
// Cada texto tiene una versión. Si cambias un texto, cambia su versión aquí
// Y en privado.version_vigente() con una migración: así todos lo vuelven a
// aceptar y queda registrado qué versión aceptó cada quien.

/** publicar_resultados (F7-06) es opcional: sin él, el staff no destaca sus resultados en el muro. */
export type TipoConsentimiento = 'descargo' | 'datos_salud' | 'publicar_resultados'

type Idioma = 'es' | 'en'

type Texto = {
  version: string
  titulo: Record<Idioma, string>
  /** Párrafos. {{gym}} se reemplaza por el nombre del gym. */
  parrafos: Record<Idioma, string[]>
  /** Lo que dice la casilla que marca el atleta. */
  acepto: Record<Idioma, string>
}

export const TEXTOS_LEGALES: Record<TipoConsentimiento, Texto> = {
  descargo: {
    version: '2026-12-28',
    titulo: {
      es: 'Descargo de responsabilidad',
      en: 'Liability waiver',
    },
    parrafos: {
      es: [
        'El entrenamiento en {{gym}} incluye ejercicio de alta intensidad: levantamiento de pesas, ejercicios gimnásticos, saltos, carrera y trabajo cardiovascular. Como toda actividad física exigente, tiene riesgos, como lesiones musculares o articulares, caídas y, en casos raros, problemas cardíacos.',
        'Declaro que estoy en condiciones de hacer este tipo de ejercicio, o que consulté a un médico si tengo alguna condición que lo pueda afectar. Me comprometo a informar al gym de mis condiciones de salud y lesiones, y a mantener esa información al día.',
        'Me comprometo a seguir las indicaciones de los coaches, a usar el equipo como me enseñen, a respetar mis propios límites y a avisar de inmediato si siento dolor, mareo o cualquier malestar.',
        'Entiendo y acepto los riesgos propios de esta actividad. Esta aceptación no libera a {{gym}} de su responsabilidad cuando un daño se deba a su negligencia, como equipo en mal estado o una instrucción claramente equivocada.',
      ],
      en: [
        'Training at {{gym}} includes high-intensity exercise: weightlifting, gymnastics, jumping, running and cardio work. Like any demanding physical activity, it carries risks, such as muscle or joint injuries, falls and, in rare cases, heart problems.',
        'I declare that I am fit for this kind of exercise, or that I have seen a doctor if I have a condition that could affect it. I will tell the gym about my health conditions and injuries, and keep that information up to date.',
        'I will follow the coaches’ instructions, use the equipment as taught, respect my own limits and speak up right away if I feel pain, dizziness or any discomfort.',
        'I understand and accept the risks inherent to this activity. This does not release {{gym}} from its responsibility when harm is caused by its negligence, such as faulty equipment or a clearly wrong instruction.',
      ],
    },
    acepto: {
      es: 'Leí y acepto el descargo de responsabilidad.',
      en: 'I have read and accept the liability waiver.',
    },
  },

  datos_salud: {
    version: '2026-12-28',
    titulo: {
      es: 'Permiso para guardar tus datos de salud',
      en: 'Permission to store your health data',
    },
    parrafos: {
      es: [
        'Para entrenar con seguridad, {{gym}} te pide datos de salud: condiciones médicas, lesiones, alergias y medicamentos. Según la Ley 8968 de Protección de la Persona frente al Tratamiento de sus Datos Personales, son datos sensibles y solo se guardan con tu permiso.',
        'Para qué se usan: para que los coaches adapten los ejercicios a tu condición y para actuar bien en una emergencia. No se usan para nada más ni se comparten con otras personas o empresas.',
        'Quién los ve: tú, el admin de {{gym}} y los coaches de las clases en las que estás inscrito. Cada vez que alguien abre tu ficha queda registrado quién fue y cuándo. Los demás atletas nunca los ven.',
        'Dónde se guardan: en los servidores de Supabase, el proveedor de la base de datos de la app, que pueden estar fuera de Costa Rica. Los datos viajan y se guardan cifrados.',
        'Tus derechos: puedes ver, corregir o borrar tus datos de salud cuando quieras desde tu perfil. También puedes retirar este permiso: al hacerlo se borra tu ficha de salud. Para cualquier consulta, habla con {{gym}}, que es el responsable de tus datos.',
        'Dar este permiso es voluntario. Sin él no puedes llenar la ficha de salud, y el gym puede pedirte esa información antes de tu primera clase.',
      ],
      en: [
        'To train safely, {{gym}} asks for your health data: medical conditions, injuries, allergies and medication. Under Costa Rica’s Law 8968 on the Protection of Personal Data, this is sensitive data and is only stored with your permission.',
        'What it is for: so coaches can adapt exercises to your condition and respond well in an emergency. It is not used for anything else or shared with other people or companies.',
        'Who sees it: you, the {{gym}} admin and the coaches of the classes you are booked into. Every time someone opens your form, who and when is logged. Other athletes never see it.',
        'Where it is stored: on the servers of Supabase, the app’s database provider, which may be outside Costa Rica. The data travels and is stored encrypted.',
        'Your rights: you can view, correct or delete your health data at any time from your profile. You can also withdraw this permission: doing so deletes your health form. For any question, contact {{gym}}, which is responsible for your data.',
        'Giving this permission is voluntary. Without it you cannot fill in the health form, and the gym may ask for that information before your first class.',
      ],
    },
    acepto: {
      es: 'Doy permiso para que {{gym}} guarde y use mis datos de salud como se explica aquí.',
      en: 'I allow {{gym}} to store and use my health data as explained here.',
    },
  },

  // F7-06: opcional; sin él, el staff no destaca sus resultados en el muro.
  publicar_resultados: {
    version: '2026-12-31',
    titulo: {
      es: 'Permiso para publicar tus resultados en el muro',
      en: 'Permission to post your results on the feed',
    },
    parrafos: {
      es: [
        'El muro de {{gym}} es un espacio dentro de la app donde coaches y admin comparten noticias, eventos y resultados destacados. Lo ven todos los miembros del gym, y solo ellos.',
        'Con este permiso, el staff puede destacar en el muro un resultado tuyo de un WOD. Se muestra tu nombre, el WOD, la fecha y tu resultado (tiempo, rondas, peso y si fue Rx o Scaled). Tus notas personales del resultado nunca se muestran. Los demás miembros pueden reaccionar a la publicación.',
        'Sin este permiso nadie puede publicar tus resultados: siguen siendo privados, solo para ti y el staff.',
        'Es voluntario y lo puedes retirar cuando quieras desde tu perfil. Al retirarlo se borran del muro los resultados tuyos que ya estaban publicados.',
      ],
      en: [
        'The {{gym}} feed is a space in the app where coaches and admins share news, events and highlighted results. All gym members can see it, and only them.',
        'With this permission, the staff can highlight one of your WOD results on the feed. It shows your name, the WOD, the date and your result (time, rounds, weight and whether it was Rx or Scaled). Your personal notes on the result are never shown. Other members can react to the post.',
        'Without this permission nobody can post your results: they stay private, only for you and the staff.',
        'It is voluntary and you can withdraw it at any time from your profile. Withdrawing it removes from the feed any of your results already posted.',
      ],
    },
    acepto: {
      es: 'Doy permiso para que {{gym}} publique mis resultados en el muro como se explica aquí.',
      en: 'I allow {{gym}} to post my results on the feed as explained here.',
    },
  },
}

export const idiomaLegal = (idioma: string | undefined): Idioma => (idioma === 'en' ? 'en' : 'es')

/** Reemplaza {{gym}} en un texto legal. */
export const conGym = (texto: string, gym: string) => texto.replaceAll('{{gym}}', gym)
