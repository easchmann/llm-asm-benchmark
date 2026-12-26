/* void lower_bound(long n, const long *sorted, long q,
                    const long *keys, long *idx)
 *
 * rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each key, binary-search the smallest i in [0, n]
 * with i == n or sorted[i] >= key, and store it in idx[t].
 */
    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    test    %rdx, %rdx
    je      .Ldone
.Louter:
    mov     (%rcx), %rax        /* rax = keys[t]               */
    xor     %r9d, %r9d          /* r9  = lo = 0                */
    mov     %rdi, %r10          /* r10 = hi = n                */
.Lsearch:
    cmp     %r10, %r9
    jae     .Lstore             /* lo >= hi: search finished   */
    lea     (%r9,%r10), %r11
    shr     $1, %r11            /* r11 = mid = (lo + hi) / 2   */
    cmp     (%rsi,%r11,8), %rax /* compare key vs sorted[mid]  */
    jle     .Lset_hi            /* key <= sorted[mid]: hi=mid  */
    lea     1(%r11), %r9        /* sorted[mid] < key: lo=mid+1 */
    jmp     .Lsearch
.Lset_hi:
    mov     %r11, %r10          /* hi = mid                    */
    jmp     .Lsearch
.Lstore:
    mov     %r9, (%r8)          /* idx[t] = lo                 */
    add     $8, %rcx            /* advance keys                */
    add     $8, %r8             /* advance idx                 */
    dec     %rdx
    jnz     .Louter
.Ldone:
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
