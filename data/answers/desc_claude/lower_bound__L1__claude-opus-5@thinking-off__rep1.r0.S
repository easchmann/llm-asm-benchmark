    .text
    .globl  lower_bound
    .type   lower_bound, @function

/* void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For each query t: idx[t] = smallest i in [0,n] with i==n or sorted[i] >= keys[t]
 *
 * Strategy: branchless binary search over a half-open interval using
 * "base + step" reduction.  Let L = floor(log2(n)) ... we use the classic
 * loop:
 *     base = 0; len = n;
 *     while (len > 1) {
 *         half = len / 2;
 *         // if sorted[base + half - 1] < key, move base forward
 *         base += (sorted[base+half-1] < key) ? (len - half) : 0;
 *         len = half;        // careful: see below
 *     }
 * We instead use the standard formulation:
 *     base = 0; len = n;
 *     while (len > 1) {
 *         half = len >> 1;
 *         base = (sorted[base + half] < key) ? base + half : base;   // wrong for lower_bound ties? no:
 *         len -= half;
 *     }
 *     result = base + (sorted[base] < key)
 * This converges to the last index with sorted[idx] < key, or stays at 0.
 * Final answer = base + (sorted[base] < key ? 1 : 0), which is exactly
 * lower_bound (returns n when all elements are < key, since base ends at n-1).
 */

lower_bound:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdx, %rdx
    jle     .Ldone
    testq   %rdi, %rdi
    jle     .Lall_zero

    /* r9 = query counter (index t) */
    xorl    %r9d, %r9d

.Lquery_loop:
    movq    (%rcx,%r9,8), %r10      /* key  */
    xorl    %eax, %eax              /* base = 0 */
    movq    %rdi, %r11              /* len  = n */

    cmpq    $1, %r11
    jle     .Lfinal

.Lstep:
    movq    %r11, %rbx
    shrq    $1, %rbx                /* half = len >> 1 */
    leaq    (%rax,%rbx), %r12       /* probe = base + half */
    subq    %rbx, %r11              /* len -= half */
    cmpq    %r10, (%rsi,%r12,8)     /* sorted[probe] ? key */
    cmovl   %r12, %rax              /* if sorted[probe] < key: base = probe */
    cmpq    $1, %r11
    jg      .Lstep

.Lfinal:
    /* result = base + (sorted[base] < key) */
    xorl    %ebx, %ebx
    cmpq    %r10, (%rsi,%rax,8)
    setl    %bl
    addq    %rbx, %rax
    movq    %rax, (%r8,%r9,8)

    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lquery_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lall_zero:
    /* n <= 0 : every answer is 0 (can't happen per spec, but be safe) */
    xorl    %r9d, %r9d
    xorl    %eax, %eax
.Lzloop:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    cmpq    %rdx, %r9
    jl      .Lzloop
    jmp     .Ldone

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
