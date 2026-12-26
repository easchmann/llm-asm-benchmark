/* call-id: 356867
 *
 * void lower_bound(long n, const long *sorted, long q,
 *                  const long *keys, long *idx)
 *
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Branchless binary search (lea / cmp / cmovl), 8 independent queries
 * processed in lockstep so that the 8 dependent loads of one level
 * overlap in the memory system (high memory-level parallelism).
 *
 * Per query the classic branchless form is used:
 *
 *   base = sorted; len = n;
 *   while (len > 1) { half = len>>1;
 *                     if (base[half] < key) base += half;
 *                     len -= half; }
 *   result = (base - sorted) + (*base < key);
 *
 * The sequence of "len"/"half" values depends only on n, so it is shared
 * by all lanes.  Every access stays inside sorted[0..n-1].
 */

    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdx, %rdx            /* q <= 0 : nothing to do        */
    jle     .Ldone
    testq   %rdi, %rdi            /* n <= 0 : all answers are 0    */
    jle     .Lzeros

    movq    %rdi, %xmm8           /* n                              */
    movq    %rsi, %xmm9           /* sorted                         */

    movq    %rdx, %rax
    andq    $7, %rax
    movq    %rax, %xmm11          /* q & 7  (tail count)            */

    movq    %rdx, %rax
    andq    $-8, %rax             /* number of queries in full blocks */
    jz      .Ltail_start
    leaq    (%rcx,%rax,8), %rax
    movq    %rax, %xmm10          /* end of the full-block key range  */

/* ------------------------------------------------------------------ */
/* main loop: 8 queries at a time                                      */
/* ------------------------------------------------------------------ */
    .p2align 4
.Lblk8:
    movq    %xmm9, %rsi           /* sorted */
    movq    %rsi, %r9
    movq    %rsi, %r10
    movq    %rsi, %r11
    movq    %rsi, %r12
    movq    %rsi, %r13
    movq    %rsi, %r14
    movq    %rsi, %r15
    movq    %rsi, %rbp

    movq    0(%rcx),  %xmm0
    movq    8(%rcx),  %xmm1
    movq    16(%rcx), %xmm2
    movq    24(%rcx), %xmm3
    movq    32(%rcx), %xmm4
    movq    40(%rcx), %xmm5
    movq    48(%rcx), %xmm6
    movq    56(%rcx), %xmm7

    movq    %xmm8, %rdx           /* len = n */
    cmpq    $2, %rdx
    jb      .Lblk8_fin            /* n == 1 */

    .p2align 4
.Lblk8_loop:
    movq    %rdx, %rax
    shrq    $1, %rax              /* half = len/2  (>= 1) */
    subq    %rax, %rdx            /* len -= half          */

    movq    %xmm0, %rdi
    leaq    (%r9,%rax,8), %rbx
    cmpq    %rdi, (%rbx)
    cmovl   %rbx, %r9

    movq    %xmm1, %rdi
    leaq    (%r10,%rax,8), %rbx
    cmpq    %rdi, (%rbx)
    cmovl   %rbx, %r10

    movq    %xmm2, %rdi
    leaq    (%r11,%rax,8), %rbx
    cmpq    %rdi, (%rbx)
    cmovl   %rbx, %r11

    movq    %xmm3, %rdi
    leaq    (%r12,%rax,8), %rbx
    cmpq    %rdi, (%rbx)
    cmovl   %rbx, %r12

    movq    %xmm4, %rdi
    leaq    (%r13,%rax,8), %rbx
    cmpq    %rdi, (%rbx)
    cmovl   %rbx, %r13

    movq    %xmm5, %rdi
    leaq    (%r14,%rax,8), %rbx
    cmpq    %rdi, (%rbx)
    cmovl   %rbx, %r14

    movq    %xmm6, %rdi
    leaq    (%r15,%rax,8), %rbx
    cmpq    %rdi, (%rbx)
    cmovl   %rbx, %r15

    movq    %xmm7, %rdi
    leaq    (%rbp,%rax,8), %rbx
    cmpq    %rdi, (%rbx)
    cmovl   %rbx, %rbp

    cmpq    $2, %rdx
    jae     .Lblk8_loop

.Lblk8_fin:
    movq    %xmm9, %rsi           /* sorted */

    movq    %xmm0, %rdi
    xorl    %eax, %eax
    cmpq    %rdi, (%r9)
    setl    %al
    subq    %rsi, %r9
    shrq    $3, %r9
    addq    %rax, %r9
    movq    %r9, 0(%r8)

    movq    %xmm1, %rdi
    xorl    %eax, %eax
    cmpq    %rdi, (%r10)
    setl    %al
    subq    %rsi, %r10
    shrq    $3, %r10
    addq    %rax, %r10
    movq    %r10, 8(%r8)

    movq    %xmm2, %rdi
    xorl    %eax, %eax
    cmpq    %rdi, (%r11)
    setl    %al
    subq    %rsi, %r11
    shrq    $3, %r11
    addq    %rax, %r11
    movq    %r11, 16(%r8)

    movq    %xmm3, %rdi
    xorl    %eax, %eax
    cmpq    %rdi, (%r12)
    setl    %al
    subq    %rsi, %r12
    shrq    $3, %r12
    addq    %rax, %r12
    movq    %r12, 24(%r8)

    movq    %xmm4, %rdi
    xorl    %eax, %eax
    cmpq    %rdi, (%r13)
    setl    %al
    subq    %rsi, %r13
    shrq    $3, %r13
    addq    %rax, %r13
    movq    %r13, 32(%r8)

    movq    %xmm5, %rdi
    xorl    %eax, %eax
    cmpq    %rdi, (%r14)
    setl    %al
    subq    %rsi, %r14
    shrq    $3, %r14
    addq    %rax, %r14
    movq    %r14, 40(%r8)

    movq    %xmm6, %rdi
    xorl    %eax, %eax
    cmpq    %rdi, (%r15)
    setl    %al
    subq    %rsi, %r15
    shrq    $3, %r15
    addq    %rax, %r15
    movq    %r15, 48(%r8)

    movq    %xmm7, %rdi
    xorl    %eax, %eax
    cmpq    %rdi, (%rbp)
    setl    %al
    subq    %rsi, %rbp
    shrq    $3, %rbp
    addq    %rax, %rbp
    movq    %rbp, 56(%r8)

    addq    $64, %rcx
    addq    $64, %r8
    movq    %xmm10, %rax
    cmpq    %rax, %rcx
    jb      .Lblk8

/* ------------------------------------------------------------------ */
/* tail: remaining q & 7 queries, one at a time                        */
/* ------------------------------------------------------------------ */
.Ltail_start:
    movq    %xmm11, %rbp
    testq   %rbp, %rbp
    je      .Ldone
    movq    %xmm9, %rsi           /* sorted */

    .p2align 4
.Ltail_q:
    movq    %xmm8, %rdx           /* len = n */
    movq    %rsi, %r9             /* base    */
    movq    (%rcx), %r10          /* key     */
    cmpq    $2, %rdx
    jb      .Ltail_fin

    .p2align 4
.Ltail_loop:
    movq    %rdx, %rax
    shrq    $1, %rax
    subq    %rax, %rdx
    leaq    (%r9,%rax,8), %rdi
    cmpq    %r10, (%rdi)
    cmovl   %rdi, %r9
    cmpq    $2, %rdx
    jae     .Ltail_loop

.Ltail_fin:
    xorl    %eax, %eax
    cmpq    %r10, (%r9)
    setl    %al
    subq    %rsi, %r9
    shrq    $3, %r9
    addq    %rax, %r9
    movq    %r9, (%r8)

    addq    $8, %rcx
    addq    $8, %r8
    decq    %rbp
    jne     .Ltail_q

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* n <= 0 : every answer is 0 (defensive; the spec guarantees n >= 1) */
.Lzeros:
    xorl    %eax, %eax
.Lzeros_loop:
    movq    %rax, (%r8)
    addq    $8, %r8
    decq    %rdx
    jne     .Lzeros_loop
    jmp     .Ldone

    .size   lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
