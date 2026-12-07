// Only wrap static UI literals; never run this over customer/model/page content.
export function ui(text){
 if(typeof text!=='string')return text;
 const parts=text.split(/ \/ | · /);if(parts.length!==2)return text;
 const chinese=parts.find(p=>/[\u3400-\u9fff]/.test(p)),english=parts.find(p=>!/[\u3400-\u9fff]/.test(p));
 return chinese&&english?(navigator.language.startsWith('zh')?chinese:english):text;
}
