/*
 * syrk: C(i,j) = beta*C(i,j) + alpha * sum_k A(i,k)*A(j,k)  for j <= i.
 * C is n x n, A is n x m, both row major.
 * ABI: rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A.
 * Leaf function, AVX/AVX2 only (no AVX-512, no external calls).
 */

        .text
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $16, %rsp

        vmovsd  %xmm0, (%rsp)           /* alpha spill */
        vmovsd  %xmm1, 8(%rsp)          /* beta  spill */

        movq    %rdi, %r15              /* r15 = n */
        movq    %rsi, %r14              /* r14 = m */
        movq    %rdx, %r12              /* r12 = C base */
        movq    %rcx, %r13              /* r13 = A base */

        vbroadcastsd 8(%rsp), %ymm12    /* ymm12 = beta x4  */
        vmovsd  (%rsp), %xmm13          /* xmm13 = alpha    */
        vmovddup %xmm12, %xmm14         /* xmm14 = beta,beta */

        xorq    %rbx, %rbx              /* i = 0 */
        movq    %r12, %rax              /* rax = Ci */
        movq    %r13, %rcx              /* rcx = Ai */

        .p2align 4
.Li:
        /* phase 1: C row i columns 0..i scaled by beta */
        leaq    8(%rax,%rbx,8), %r10    /* end = Ci + 8*(i+1) */
        movq    %rax, %r11              /* walker p */

        .p2align 4
.Lp1_vec:
        leaq    32(%r11), %r8
        cmpq    %r10, %r8
        ja      .Lp1_tail
        vmovupd (%r11), %ymm0
        vmulpd  %ymm12, %ymm0, %ymm0
        vmovupd %ymm0, (%r11)
        addq    $32, %r11
        jmp     .Lp1_vec

.Lp1_tail:
        leaq    16(%r11), %r8
        cmpq    %r10, %r8
        ja      .Lp1_one
        vmovupd (%r11), %xmm0
        vmulpd  %xmm14, %xmm0, %xmm0
        vmovupd %xmm0, (%r11)
        addq    $16, %r11

.Lp1_one:
        cmpq    %r10, %r11
        jae     .Lp1_done
        vmovsd  (%r11), %xmm0
        vmulsd  %xmm14, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)
.Lp1_done:

        /* phase 2: for j = 0 .. i add alpha * dot(A row i, A row j) */
        movq    %r13, %rdx              /* rdx = Aj, starts at row 0 */
        movq    %rax, %rdi              /* rdi = Cij, starts at col 0 */
        leaq    1(%rbx), %rsi           /* j countdown = i+1 */

        .p2align 4
.Lj:
        movq    %rcx, %r8
        movq    %rdx, %r9
        movq    %r14, %r11              /* remaining = m */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2

.Ldot8:
        cmpq    $8, %r11
        jb      .Ldot4
        vmovupd (%r8), %ymm3
        vmovupd (%r9), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm0, %ymm0
        vmovupd 32(%r8), %ymm3
        vmovupd 32(%r9), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %r8
        addq    $64, %r9
        subq    $8, %r11
        jmp     .Ldot8

.Ldot4:
        cmpq    $4, %r11
        jb      .Ldot_scalar
        vmovupd (%r8), %ymm3
        vmovupd (%r9), %ymm4
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $32, %r8
        addq    $32, %r9
        subq    $4, %r11

.Ldot_scalar:
        vxorpd  %xmm5, %xmm5, %xmm5
        testq   %r11, %r11
        jz      .Ldot_reduce
.Ldot_sloop:
        vmovsd  (%r8), %xmm6
        vmovsd  (%r9), %xmm7
        vmulsd  %xmm7, %xmm6, %xmm6
        vaddsd  %xmm6, %xmm5, %xmm5
        addq    $8, %r8
        addq    $8, %r9
        decq    %r11
        jnz     .Ldot_sloop

.Ldot_reduce:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm3
        vaddpd  %xmm3, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0

        vmulsd  %xmm13, %xmm0, %xmm0
        vaddsd  (%rdi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rdi)

        addq    $8, %rdi
        leaq    (%rdx,%r14,8), %rdx
        decq    %rsi
        jnz     .Lj

        leaq    (%rax,%r15,8), %rax
        leaq    (%rcx,%r14,8), %rcx
        incq    %rbx
        cmpq    %r15, %rbx
        jb      .Li

        vzeroupper
        addq    $16, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
