/* bicg: s = A^T * r ; q = A * p
 * A is n x m, row-major. s,p have m elements; q,r have n elements.
 *
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r)
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    8(%rsp), %rax           /* r */
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        movq    %rax, %r10              /* r10 = r */

/* ---------- zero s[0..m-1] ---------- */
        vxorpd  %xmm0, %xmm0, %xmm0     /* zeroes full ymm0 */
        xorq    %rax, %rax
        movq    %rdi, %rbx
        andq    $-4, %rbx
.Lzv:
        cmpq    %rbx, %rax
        jge     .Lzs
        vmovupd %ymm0, (%rcx,%rax,8)
        addq    $4, %rax
        jmp     .Lzv
.Lzs:
        cmpq    %rdi, %rax
        jge     .Lzdone
        vmovsd  %xmm0, (%rcx,%rax,8)
        incq    %rax
        jmp     .Lzs
.Lzdone:

/* ---------- setup ---------- */
        movq    %rdi, %r12
        shlq    $3, %r12                /* r12 = stride = m*8 */
        leaq    (%r12,%r12,2), %r13     /* r13 = 3*stride */
        leaq    0(,%r12,4), %r14        /* r14 = 4*stride */
        xorq    %r11, %r11              /* i = 0 */

/* ---------- 4 rows at a time ---------- */
        .p2align 4
.Lrow4:
        movq    %r11, %rax
        addq    $4, %rax
        cmpq    %rsi, %rax
        jg      .Lrows1

        vbroadcastsd (%r10,%r11,8), %ymm10
        vbroadcastsd 8(%r10,%r11,8), %ymm11
        vbroadcastsd 16(%r10,%r11,8), %ymm12
        vbroadcastsd 24(%r10,%r11,8), %ymm13
        vxorpd  %xmm6, %xmm6, %xmm6
        vxorpd  %xmm7, %xmm7, %xmm7
        vxorpd  %xmm8, %xmm8, %xmm8
        vxorpd  %xmm9, %xmm9, %xmm9

        movq    %rdx, %rax              /* A cursor (row i)      */
        movq    %rcx, %r15              /* s cursor              */
        movq    %r9,  %rbp              /* p cursor              */
        movq    %r12, %rbx
        andq    $-32, %rbx
        addq    %rdx, %rbx              /* end of vectorized part */

        .p2align 4
.Lv4:
        cmpq    %rbx, %rax
        jae     .Lv4end
        vmovupd (%rax), %ymm0
        vmovupd (%rax,%r12,1), %ymm1
        vmovupd (%rax,%r12,2), %ymm2
        vmovupd (%rax,%r13,1), %ymm3
        vmovupd (%rbp), %ymm4
        vmovupd (%r15), %ymm5

        vmulpd  %ymm10, %ymm0, %ymm14
        vaddpd  %ymm14, %ymm5, %ymm5
        vmulpd  %ymm11, %ymm1, %ymm15
        vaddpd  %ymm15, %ymm5, %ymm5
        vmulpd  %ymm12, %ymm2, %ymm14
        vaddpd  %ymm14, %ymm5, %ymm5
        vmulpd  %ymm13, %ymm3, %ymm15
        vaddpd  %ymm15, %ymm5, %ymm5
        vmovupd %ymm5, (%r15)

        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm6, %ymm6
        vmulpd  %ymm4, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm7, %ymm7
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm9, %ymm9

        addq    $32, %rax
        addq    $32, %r15
        addq    $32, %rbp
        jmp     .Lv4
.Lv4end:
        /* horizontal sums of the four q accumulators */
        vextractf128 $1, %ymm6, %xmm14
        vaddpd  %xmm14, %xmm6, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6
        vextractf128 $1, %ymm7, %xmm14
        vaddpd  %xmm14, %xmm7, %xmm7
        vhaddpd %xmm7, %xmm7, %xmm7
        vextractf128 $1, %ymm8, %xmm14
        vaddpd  %xmm14, %xmm8, %xmm8
        vhaddpd %xmm8, %xmm8, %xmm8
        vextractf128 $1, %ymm9, %xmm14
        vaddpd  %xmm14, %xmm9, %xmm9
        vhaddpd %xmm9, %xmm9, %xmm9

        leaq    (%rdx,%r12), %rbx       /* end of row i */
        .p2align 4
.Ls4:
        cmpq    %rbx, %rax
        jae     .Ls4end
        vmovsd  (%rax), %xmm0
        vmovsd  (%rax,%r12,1), %xmm1
        vmovsd  (%rax,%r12,2), %xmm2
        vmovsd  (%rax,%r13,1), %xmm3
        vmovsd  (%rbp), %xmm4
        vmovsd  (%r15), %xmm5

        vmulsd  %xmm10, %xmm0, %xmm14
        vaddsd  %xmm14, %xmm5, %xmm5
        vmulsd  %xmm11, %xmm1, %xmm15
        vaddsd  %xmm15, %xmm5, %xmm5
        vmulsd  %xmm12, %xmm2, %xmm14
        vaddsd  %xmm14, %xmm5, %xmm5
        vmulsd  %xmm13, %xmm3, %xmm15
        vaddsd  %xmm15, %xmm5, %xmm5
        vmovsd  %xmm5, (%r15)

        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        vmulsd  %xmm4, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7
        vmulsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm8, %xmm8
        vmulsd  %xmm4, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm9, %xmm9

        addq    $8, %rax
        addq    $8, %r15
        addq    $8, %rbp
        jmp     .Ls4
.Ls4end:
        vmovsd  %xmm6, (%r8,%r11,8)
        vmovsd  %xmm7, 8(%r8,%r11,8)
        vmovsd  %xmm8, 16(%r8,%r11,8)
        vmovsd  %xmm9, 24(%r8,%r11,8)

        addq    %r14, %rdx
        addq    $4, %r11
        jmp     .Lrow4

/* ---------- remaining rows, one at a time ---------- */
        .p2align 4
.Lrows1:
        cmpq    %rsi, %r11
        jge     .Ldone

        vbroadcastsd (%r10,%r11,8), %ymm10
        vxorpd  %xmm6, %xmm6, %xmm6

        movq    %rdx, %rax
        movq    %rcx, %r15
        movq    %r9,  %rbp
        movq    %r12, %rbx
        andq    $-32, %rbx
        addq    %rdx, %rbx

        .p2align 4
.Lv1:
        cmpq    %rbx, %rax
        jae     .Lv1end
        vmovupd (%rax), %ymm0
        vmovupd (%r15), %ymm5
        vmovupd (%rbp), %ymm4
        vmulpd  %ymm10, %ymm0, %ymm14
        vaddpd  %ymm14, %ymm5, %ymm5
        vmovupd %ymm5, (%r15)
        vmulpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm6, %ymm6
        addq    $32, %rax
        addq    $32, %r15
        addq    $32, %rbp
        jmp     .Lv1
.Lv1end:
        vextractf128 $1, %ymm6, %xmm14
        vaddpd  %xmm14, %xmm6, %xmm6
        vhaddpd %xmm6, %xmm6, %xmm6

        leaq    (%rdx,%r12), %rbx
        .p2align 4
.Ls1:
        cmpq    %rbx, %rax
        jae     .Ls1end
        vmovsd  (%rax), %xmm0
        vmovsd  (%r15), %xmm5
        vmovsd  (%rbp), %xmm4
        vmulsd  %xmm10, %xmm0, %xmm14
        vaddsd  %xmm14, %xmm5, %xmm5
        vmovsd  %xmm5, (%r15)
        vmulsd  %xmm4, %xmm0, %xmm0
        vaddsd  %xmm0, %xmm6, %xmm6
        addq    $8, %rax
        addq    $8, %r15
        addq    $8, %rbp
        jmp     .Ls1
.Ls1end:
        vmovsd  %xmm6, (%r8,%r11,8)
        addq    %r12, %rdx
        incq    %r11
        jmp     .Lrows1

.Ldone:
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
