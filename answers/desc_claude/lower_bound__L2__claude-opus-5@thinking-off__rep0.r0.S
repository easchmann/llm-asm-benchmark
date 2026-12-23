/* call-id: 096789 */
/* void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
 *
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * idx[t] = min { i in [0,n] : i == n or sorted[i] >= keys[t] }
 *
 * Branchless binary search:
 *   p    = 1 << floor(log2(n))          (largest power of two <= n)
 *   off  = n - p
 *   base = (sorted[off] < key) ? off : 0
 *   for (step = p/2; step; step >>= 1)
 *       if (sorted[base+step] < key) base += step
 *   idx = base + (sorted[base] < key)
 *
 * Every probe index lies in [0, n-1]; the final +1 produces n when all
 * elements are smaller than the key.
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function

lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    testq   %rdx, %rdx
    jle     .Ldone                  /* q <= 0 : nothing to write */

    movq    %rcx, %r14              /* r14 = keys (save before using cl) */
    movq    %r8,  %r13              /* r13 = idx                        */
    movq    %rdx, %r12              /* r12 = q                          */

    testq   %rdi, %rdi
    jle     .Lzero_n                /* defensive: n <= 0 -> all zeros   */

    bsrq    %rdi, %rcx              /* rcx = floor(log2(n))             */
    movl    $1, %r9d
    shlq    %cl, %r9                /* r9  = p                          */

    movq    %rdi, %r11
    subq    %r9,  %r11              /* r11 = n - p                      */
    shrq    $1,   %r9               /* r9  = p/2 = initial step         */

    xorl    %ebp, %ebp              /* t = 0 */

.Lquery_loop:
    movq    (%r14,%rbp,8), %rbx     /* key */

    xorl    %eax, %eax              /* base = 0 */
    cmpq    %rbx, (%rsi,%r11,8)     /* sorted[n-p] vs key */
    cmovl   %r11, %rax              /* if less -> base = n-p */

    movq    %r9, %rcx               /* step */
    testq   %rcx, %rcx
    jz      .Lfinal                 /* n == 1 -> no steps */

    .p2align 4
.Lstep_loop:
    leaq    (%rax,%rcx), %rdx       /* mid = base + step */
    cmpq    %rbx, (%rsi,%rdx,8)     /* sorted[mid] vs key */
    cmovl   %rdx, %rax              /* if sorted[mid] < key -> base = mid */
    shrq    $1, %rcx
    jnz     .Lstep_loop

.Lfinal:
    xorl    %edx, %edx
    cmpq    %rbx, (%rsi,%rax,8)     /* sorted[base] vs key */
    setl    %dl                     /* 1 if sorted[base] < key */
    addq    %rdx, %rax
    movq    %rax, (%r13,%rbp,8)

    incq    %rbp
    cmpq    %r12, %rbp
    jb      .Lquery_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lzero_n:
    xorl    %eax, %eax
.Lzl:
    movq    $0, (%r13,%rax,8)
    incq    %rax
    cmpq    %r12, %rax
    jb      .Lzl
    jmp     .Ldone

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
