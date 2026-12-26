/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 * For each query t in 0..q-1:
 *   idx[t] = smallest i in 0..n such that (i == n) or (sorted[i] >= keys[t])
 *
 * Implementation: classic binary search per query.
 *   Invariant: result lies in [lo, hi].
 *   mid = (lo + hi) / 2
 *   if key > sorted[mid]  : lo = mid + 1   (strictly: answer is past mid)
 *   else                  : hi = mid       (sorted[mid] >= key: answer <= mid)
 *   loop while lo < hi; answer is lo.
 *
 * SysV AMD64 register usage:
 *   rdi = n        (kept)
 *   rsi = sorted   (kept)
 *   rdx = q        (kept)
 *   rcx = keys     (kept)
 *   r8  = idx      (kept)
 *   rbx = t (query loop counter, callee-saved - pushed/popped)
 *   rax = lo
 *   r11 = hi
 *   r9  = mid
 *   r10 = current key
 *
 * Note: comments use C-style "slash-star" syntax because GNU .S files
 * pass through the C preprocessor, which treats a leading "#" as a
 * directive and breaks the build.
 */

    .text
    .p2align 4
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    push    %rbx
    xor     %ebx, %ebx              /* t = 0 */

.Lquery_loop:
    cmp     %rdx, %rbx              /* t vs q */
    jae     .Ldone

    mov     (%rcx,%rbx,8), %r10     /* key = keys[t] */

    xor     %eax, %eax              /* lo = 0 */
    mov     %rdi, %r11              /* hi = n */

.Lsearch_loop:
    cmp     %r11, %rax              /* lo >= hi ? */
    jae     .Lfound

    lea     (%rax,%r11), %r9        /* r9 = lo + hi (no overflow: both <= n) */
    shr     $1, %r9                 /* mid = (lo + hi) / 2 */

    cmp     (%rsi,%r9,8), %r10      /* key - sorted[mid] */

    jg      .Lgo_right              /* key > sorted[mid]: search right half */
    mov     %r9, %r11               /* hi = mid (sorted[mid] >= key) */
    jmp     .Lsearch_loop

.Lgo_right:
    lea     1(%r9), %rax            /* lo = mid + 1 */
    jmp     .Lsearch_loop

.Lfound:
    mov     %rax, (%r8,%rbx,8)      /* idx[t] = lo */
    inc     %rbx
    jmp     .Lquery_loop

.Ldone:
    pop     %rbx
    ret
    .size   lower_bound, .-lower_bound
