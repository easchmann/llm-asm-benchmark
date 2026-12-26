        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* Load the seventh argument before changing the stack pointer. */
        movq    8(%rsp), %r11           /* r */

        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* m */
        movq    %rsi, %r13              /* n */
        movq    %rdx, %r14              /* current row of A */
        movq    %rcx, %r15              /* s */
        movq    %r8, %rbx               /* q */
        movq    %r9, %rbp               /* p */

        movq    %rdi, %r10
        shlq    $3, %r10                /* row stride: 8*m bytes */

        movq    %rdi, %r8
        andq    $-4, %r8                /* M4 = m rounded down to a multiple of 4 */

        /* Initialize every element of s to zero. */
        vxorpd  %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax              /* j = 0 */

.Lzero_vectors:
        cmpq    %r8, %rax
        jae     .Lzero_tail
        vmovupd %ymm0, (%r15,%rax,8)
        addq    $4, %rax
        jmp     .Lzero_vectors

.Lzero_tail:
        cmpq    %r12, %rax
        jae     .Lrows_begin
        vmovsd  %xmm0, (%r15,%rax,8)
        incq    %rax
        jmp     .Lzero_tail

.Lrows_begin:
        xorl    %edi, %edi              /* i = 0 */

.Lrow_loop:
        vbroadcastsd (%r11,%rdi,8), %ymm3  /* r[i] in every lane */
        vxorpd  %ymm0, %ymm0, %ymm0        /* packed q accumulator */
        xorl    %eax, %eax                 /* j = 0 */

.Lvector_loop:
        cmpq    %r8, %rax
        jae     .Lreduce_q

        vmovupd (%r14,%rax,8), %ymm1       /* A[i,j..j+3] */

        vmulpd  (%rbp,%rax,8), %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0        /* accumulate A*p for q[i] */

        vmulpd  %ymm3, %ymm1, %ymm2        /* A[i,j..j+3] * r[i] */
        vaddpd  (%r15,%rax,8), %ymm2, %ymm2
        vmovupd %ymm2, (%r15,%rax,8)       /* update s[j..j+3] */

        addq    $4, %rax
        jmp     .Lvector_loop

.Lreduce_q:
        /* Sum the four packed q accumulators into the low double of xmm0. */
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_tail:
        cmpq    %r12, %rax
        jae     .Lstore_q

        vmovsd  (%r14,%rax,8), %xmm1       /* A[i,j] */

        vmulsd  (%rbp,%rax,8), %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0        /* q[i] += A[i,j] * p[j] */

        vmulsd  %xmm3, %xmm1, %xmm2
        vaddsd  (%r15,%rax,8), %xmm2, %xmm2
        vmovsd  %xmm2, (%r15,%rax,8)       /* s[j] += A[i,j] * r[i] */

        incq    %rax
        jmp     .Lscalar_tail

.Lstore_q:
        vmovsd  %xmm0, (%rbx,%rdi,8)

        incq    %rdi
        addq    %r10, %r14
        cmpq    %r13, %rdi
        jb      .Lrow_loop

        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
