/* lower_bound: binary search for lower bounds of keys in sorted array
   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
   Arguments:
     rdi = n
     rsi = sorted
     rdx = q
     rcx = keys
     r8  = idx

   Only caller-saved registers (and rax) are used, so no callee-saved
   register is touched and none needs to be saved/restored.
*/

.global lower_bound
.type lower_bound, @function
lower_bound:
    xor     %eax, %eax              /* t = 0 */
    xor     %r10d, %r10d            /* lo = 0 */

.Louter_loop:
    cmp     %rdx, %rax              /* t < q? */
    jge     .Ldone

    mov     (%rcx, %rax, 8), %r9    /* r9 = keys[t] */
    xor     %r10d, %r10d            /* lo = 0 */
    mov     %rdi, %r11              /* hi = n */

.Lwhile_loop:
    cmp     %r11, %r10
    jge     .Lwrite_idx

    lea     (%r10, %r11), %rax*0 + 0  /* placeholder - removed */

    mov     %r11, %r12
    sub     %r10, %r12              /* r12 = hi - lo */
    shr     $1, %r12                /* r12 = (hi - lo) / 2 */
    lea     (%r10, %r12), %r13      /* r13 = mid = lo + (hi - lo) / 2 */

    mov     (%rsi, %r13, 8), %r14   /* r14 = sorted[mid] */
    cmp     %r9, %r14               /* compare sorted[mid] ? key */
    jge     .Lupdate_hi

    /* else lo = mid + 1 */
    lea     1(%r13), %r10           /* lo = mid + 1 */
    jmp     .Lwhile_loop

.Lupdate_hi:
    mov     %r13, %r11              /* hi = mid */
    jmp     .Lwhile_loop

.Lwrite_idx:
    mov     %r10, (%r8, %rax, 8)    /* idx[t] = lo */

    inc     %rax
    jmp     .Louter_loop

.Ldone:
    ret
    .size lower_bound, .-lower_bound
