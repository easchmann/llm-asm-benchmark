/* lower_bound: branchless binary search, 4 queries interleaved
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 * Algorithm (per query, K = largest power of two <= n):
 *
 *   base = (sorted[K-1] < key) ? n-K : 0;        // overlap step
 *   for (s = K>>1; s; s >>= 1)                   // fixed, data-independent
 *       if (sorted[base+s-1] < key) base += s;   //   step sequence
 *   if (sorted[base] < key) base += 1;           // last bit
 *   idx[t] = base;
 *
 * Invariant: answer in [base, base+2s] and base+2s <= n, so every load
 * index (base+s-1, resp. base) is in [0,n-1]: no out-of-bounds access.
 * The step sequence depends only on n, hence all four interleaved lanes
 * run in lockstep and the four dependent loads are in flight together.
 *
 * call-id: 821280
 */

    .text
    .globl  lower_bound
    .type   lower_bound,@function
lower_bound:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp               /* (%rsp)=n-K , 8(%rsp)=K>>1 */

    movq    %rcx, %rbp              /* keys   */
    movq    %rdx, %r9               /* q      */
                                    /* %rsi = sorted, %r8 = idx   */

    testq   %r9, %r9
    jle     .Lepi
    testq   %rdi, %rdi
    jle     .Lzeros                 /* n <= 0  -> all answers 0   */

    bsrq    %rdi, %rcx              /* m = floor(log2 n)          */
    movl    $1, %eax
    shlq    %cl, %rax               /* K = 1<<m                   */
    movq    %rdi, %r10
    subq    %rax, %r10
    movq    %r10, (%rsp)            /* n - K                      */
    movq    -8(%rsi,%rax,8), %r11   /* pivot = sorted[K-1]        */
    shrq    $1, %rax
    movq    %rax, 8(%rsp)           /* s0 = K>>1                  */

    cmpq    $4, %r9
    jl      .Ltail

/* ---------------- 4 queries at a time ---------------- */
    .p2align 4
.Lgroup:
    movq    (%rbp), %r12
    movq    8(%rbp), %r13
    movq    16(%rbp), %r14
    movq    24(%rbp), %r15

    /* overlap step: base = (pivot < key) ? n-K : 0 */
    xorl    %eax, %eax
    xorl    %ecx, %ecx
    xorl    %edx, %edx
    xorl    %edi, %edi
    cmpq    %r12, %r11
    cmovl   (%rsp), %rax
    cmpq    %r13, %r11
    cmovl   (%rsp), %rcx
    cmpq    %r14, %r11
    cmovl   (%rsp), %rdx
    cmpq    %r15, %r11
    cmovl   (%rsp), %rdi

    movq    8(%rsp), %rbx           /* s = K>>1 */
    testq   %rbx, %rbx
    jz      .Lfin4

    .p2align 4
.Lstep4:
    leaq    (%rax,%rbx), %r10
    cmpq    %r12, -8(%rsi,%r10,8)
    cmovl   %r10, %rax

    leaq    (%rcx,%rbx), %r10
    cmpq    %r13, -8(%rsi,%r10,8)
    cmovl   %r10, %rcx

    leaq    (%rdx,%rbx), %r10
    cmpq    %r14, -8(%rsi,%r10,8)
    cmovl   %r10, %rdx

    leaq    (%rdi,%rbx), %r10
    cmpq    %r15, -8(%rsi,%r10,8)
    cmovl   %r10, %rdi

    shrq    $1, %rbx
    jnz     .Lstep4

.Lfin4:
    /* final step (s == 1): test sorted[base] */
    leaq    1(%rax), %r10
    cmpq    %r12, (%rsi,%rax,8)
    cmovl   %r10, %rax

    leaq    1(%rcx), %r10
    cmpq    %r13, (%rsi,%rcx,8)
    cmovl   %r10, %rcx

    leaq    1(%rdx), %r10
    cmpq    %r14, (%rsi,%rdx,8)
    cmovl   %r10, %rdx

    leaq    1(%rdi), %r10
    cmpq    %r15, (%rsi,%rdi,8)
    cmovl   %r10, %rdi

    movq    %rax, (%r8)
    movq    %rcx, 8(%r8)
    movq    %rdx, 16(%r8)
    movq    %rdi, 24(%r8)

    addq    $32, %rbp
    addq    $32, %r8
    subq    $4, %r9
    cmpq    $4, %r9
    jge     .Lgroup

/* ---------------- remaining queries ---------------- */
.Ltail:
    testq   %r9, %r9
    jle     .Lepi

    .p2align 4
.Lone:
    movq    (%rbp), %r12
    xorl    %eax, %eax
    cmpq    %r12, %r11
    cmovl   (%rsp), %rax

    movq    8(%rsp), %rbx
    testq   %rbx, %rbx
    jz      .Lfin1

    .p2align 4
.Lstep1:
    leaq    (%rax,%rbx), %r10
    cmpq    %r12, -8(%rsi,%r10,8)
    cmovl   %r10, %rax
    shrq    $1, %rbx
    jnz     .Lstep1

.Lfin1:
    leaq    1(%rax), %r10
    cmpq    %r12, (%rsi,%rax,8)
    cmovl   %r10, %rax

    movq    %rax, (%r8)
    addq    $8, %rbp
    addq    $8, %r8
    decq    %r9
    jnz     .Lone
    jmp     .Lepi

/* ---------------- degenerate n <= 0 ---------------- */
    .p2align 4
.Lzeros:
    movq    $0, (%r8)
    addq    $8, %r8
    decq    %r9
    jnz     .Lzeros

.Lepi:
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   lower_bound,.-lower_bound

    .section .note.GNU-stack,"",@progbits
