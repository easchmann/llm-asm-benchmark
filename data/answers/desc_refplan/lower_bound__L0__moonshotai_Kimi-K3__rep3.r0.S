/* lower_bound: for each key, find first index i in [0,n] such that
 * sorted[i] >= key (sorted is non-decreasing, longs).
 *
 * System V calling convention:
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 * Uses only caller-saved registers; no stack usage, no calls.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    test    %rdx, %rdx
    jle     .Ldone                  /* q <= 0: nothing to do (q >= 1 per spec) */

.Lkey_loop:
    mov     (%rcx), %r10            /* r10 = key = keys[t] */
    xor     %r11d, %r11d            /* r11 = lo = 0 */
    mov     %rdi, %rax              /* rax = hi = n */

.Lbs_loop:
    cmp     %rax, %r11              /* lo - hi */
    jge     .Lbs_done               /* while (lo < hi) */

    mov     %rax, %r9
    sub     %r11, %r9               /* r9 = hi - lo (positive) */
    shr     %r9                     /* r9 = (hi - lo) / 2 */
    add     %r11, %r9               /* r9 = mid = lo + (hi - lo) / 2 */

    cmp     %r10, (%rsi,%r9,8)      /* sorted[mid] - key (signed) */
    jge     .Lset_hi                /* sorted[mid] >= key -> hi = mid */
    lea     1(%r9), %r11            /* else lo = mid + 1 */
    jmp     .Lbs_loop

.Lset_hi:
    mov     %r9, %rax               /* hi = mid */
    jmp     .Lbs_loop

.Lbs_done:
    mov     %r11, (%r8)             /* idx[t] = lo */
    add     $8, %rcx                /* keys++ */
    add     $8, %r8                 /* idx++ */
    dec     %rdx
    jne     .Lkey_loop

.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
