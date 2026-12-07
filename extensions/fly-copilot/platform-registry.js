export const platforms=Object.freeze({
 whatsapp:{name:'WhatsApp',origin:'https://web.whatsapp.com/*',url:'https://web.whatsapp.com/'},
 messenger:{name:'Messenger',origin:'https://www.messenger.com/*',url:'https://www.messenger.com/'},
 facebook:{name:'Facebook',origin:'https://www.facebook.com/*',url:'https://www.facebook.com/messages/'},
 facebook_business:{name:'Business Inbox',origin:'https://business.facebook.com/*',url:'https://business.facebook.com/latest/inbox/'}
});
export function detectPlatform(url){try{const u=new URL(url);if(u.protocol!=='https:'||u.username||u.password)return null;
 if(u.hostname==='web.whatsapp.com')return 'whatsapp';
 if(u.hostname==='www.messenger.com')return 'messenger';
 if(u.hostname==='www.facebook.com'&&/^\/messages(?:\/|$)/.test(u.pathname))return 'facebook';
 if(u.hostname==='business.facebook.com'&&/^\/latest\/inbox(?:\/|$)/.test(u.pathname))return 'facebook_business';
 return null;}catch{return null;}}
export const siteOrigins=Object.values(platforms).map(p=>p.origin);
