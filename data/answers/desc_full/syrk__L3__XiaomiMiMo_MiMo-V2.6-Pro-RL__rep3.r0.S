        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $56, %rsp

        vmovapd %xmm0, %xmm13               /* alpha */
        vmovapd %xmm1, %xmm12               /* beta  */

        movq    %rdi, %rbx                  /* n */
        movq    %rsi, %r14                  /* m */
        movq    %rcx, %r13                  /* A */
        movq    %rdx, %r12                  /* C */

        /* row block size: clamp(2048/m, 2, 32) */
        movq    $32, %rax
        cmpq    $64, %r14
        jbe     .Lpbdone
        movq    $16, %rax
        cmpq    $128, %r14
        jbe     .Lpbdone
        movq    $8, %rax
        cmpq    $512, %r14
        jbe     .Lpbdone
        movq    $2, %rax
.Lpbdone:
        movq    %rax, %rbp                  /* pb */

        movq    $0, 16(%rsp)                /* i0 = 0 */
.Li0:
        movq    16(%rsp), %rax
        cmpq    %rbx, %rax
        jge     .Ldone

        leaq    (%rax,%rbp), %r11           /* iend = i0 + pb */
        cmpq    %rbx, %r11
        cmovg   %rbx, %r11
        movq    %r11, 32(%rsp)              /* iend */

        movq    16(%rsp), %rax
        imulq   %r14, %rax                  /* i0*m */
        leaq    (%r13,%rax,8), %r15         /* &A[i0][0] */
        movq    16(%rsp), %rax
        imulq   %rbx, %rax                  /* i0*n */
        leaq    (%r12,%rax,8), %r10         /* &C[i0][0] */

        movq    $0, 24(%rsp)                /* j0 = 0 */
.Lj0:
        movq    24(%rsp), %r8
        movq    16(%rsp), %rax
        cmpq    %r8, %rax
        jl      .Lnext_i0                   /* j0 > i0 : finished with this i block */

        movq    %r8, %r11
        addq    %rbp, %r11
        cmpq    %rbx, %r11
        cmovg   %rbx, %r11
        movq    %r11, 48(%rsp)              /* jend = min(j0+pb, n) */

        movq    24(%rsp), %rax
        imulq   %r14, %rax                  /* j0*m */
        leaq    (%r13,%rax,8), %r11         /* &A[j0][0] */

        movq    16(%rsp), %rax
        movq    %rax, 40(%rsp)              /* i = i0 */
.Li:
        movq    40(%rsp), %rax
        cmpq    32(%rsp), %rax
        jge     .Lnext_j0

        incq    %rax                        /* i+1 */
        cmpq    48(%rsp), %rax
        cmovg   48(%rsp), %rax              /* min(i+1, jend) */
        subq    24(%rsp), %rax              /* - j0  -> number of dots */
        movq    %rax, %rdi

        movq    24(%rsp), %rcx
        leaq    (%r10,%rcx,8), %r8          /* &C[i][j0] */
        movq    %r11, %r9                   /* &A[j0][0] */

.Ldot:
        /* ---------- dot(A[i][:], A[j][:]), y cursor advances by m ---------- */
        movq    %r15, %rdx                  /* x cursor */
        movq    %r14, %rcx                  /* m        */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm14, %ymm14, %ymm14

        movq    %rcx, %rax
        shrq    $4, %rax
        jz      .Lrem
.L16:
        vmovupd (%rdx), %ymm4
        vmulpd  (%r9), %ymm4, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        vmovupd 32(%rdx), %ymm5
        vmulpd  32(%r9), %ymm5, %ymm9
        vaddpd  %ymm9, %ymm1, %ymm1
        vmovupd 64(%rdx), %ymm6
        vmulpd  64(%r9), %ymm6, %ymm10
        vaddpd  %ymm10, %ymm2, %ymm2
        vmovupd 96(%rdx), %ymm7
        vmulpd  96(%r9), %ymm7, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        addq    $128, %rdx
        addq    $128, %r9
        decq    %rax
        jnz     .L16
.Lrem:
        movq    %rcx, %rax
        andq    $15, %rax
.L4:
        cmpq    $4, %rax
        jb      .L1
        vmovupd (%rdx), %ymm4
        vmulpd  (%r9), %ymm4, %ymm8
        vaddpd  %ymm8, %ymm0, %ymm0
        addq    $32, %rdx
        addq    $32, %r9
        subq    $4, %rax
        jmp     .L4
.L1:
        testq   %rax, %rax
        jz      .Lsum
.Lls:
        vmovsd  (%rdx), %xmm5
        vmulsd  (%r9), %xmm5, %xmm5
        vaddsd  %xmm5, %xmm14, %xmm14
        addq    $8, %rdx
        addq    $8, %r9
        decq    %rax
        jnz     .Lls
.Lsum:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vaddsd  %xmm14, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0

        /* C[i][j] = alpha * s + beta * C[i][j] */
        vmulsd  %xmm13, %xmm0, %xmm0        /* alpha * s */
        vmovsd  (%r8), %xmm9
        vmulsd  %xmm12, %xmm9, %xmm9        /* beta * C  */
        vaddsd  %xmm0, %xmm9, %xmm9
        vmovsd  %xmm9, (%r8)

        addq    $8, %r8
        decq    %rdi
        jnz     .Ldot

        leaq    (%r15,%r14,8), %r15          /* next row of A */
        leaq    (%r10,%rbx,8), %r10          /* next row of C */
        incq    40(%rsp)
        jmp     .Li

.Lnext_j0:
        movq    24(%rsp), %rax
        addq    %rbp, %rax
        movq    %rax, 24(%rsp)
        jmp     .Lj0

.Lnext_i0:
        movq    16(%rsp), %rax
        addq    %rbp, %rax
        movq    %rax, 16(%rsp)
        jmp     .Li0

.Ldone:
        vzeroupper
        addq    $56, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   syrk, .-syrk
