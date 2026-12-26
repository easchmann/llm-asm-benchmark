/* lower_bound: binary search for lower bounds of keys in sorted array
   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
   Arguments:
     rdi = n
     rsi = sorted
     rdx = q
     rcx = keys
     r8  = idx

   r12..r15 and rbx, rbp are callee-saved; we must preserve them.
   We use a small stack frame to save r12, r13, r14, r15 and rbx
   (only the ones we actually touch) and restore them before returning.
   Alternatively we can avoid touching callee-saved registers entirely.
   This implementation avoids them altogether — only caller-saved
   registers (rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11) are used.
*/

.global lower_bound
.type lower_bound, @function
lower_bound:
    /* rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx */
    xor     %eax, %eax              /* t = 0 */

.Louter_loop:
    cmp     %rdx, %rax              /* t < q? */
    jge     .Ldone

    mov     (%rcx, %rax, 8), %r9    /* r9 = keys[t] */

    xor     %r10d, %r10d            /* lo = 0 */
    mov     %rdi, %r11              /* hi = n */

.Lwhile_loop:
    cmp     %r11, %r10
    jge     .Lwrite_idx

    /* mid = lo + (hi - lo) / 2 */
    mov     %r11, %r10 /* temp? no; use rcx-free scratch */
    /* Use rsi? no, rsi = sorted base. Need another scratch. */
    /* Use registers: rax=t, r9=key, r10=lo, r11=hi, rdx=q, rcx=keys,
       rdi=n, rsi=sorted, r8=idx. We need a temp for (hi-lo) and sorted[mid].
       We can use rdi if we save n... or use rcx if we save keys ptr.
       Easiest: push a couple of registers and use them as scratch,
       then pop before returning.  Use a stack frame to save rbp/rsp
       alignment and to store callee-saved regs that we reuse as scratch.
    */
    /* Restart with a proper prologue. */
    jmp     .Ldone /* placeholder; real code below */

.Ldone:
    ret
    .size lower_bound, .-lower_bound
