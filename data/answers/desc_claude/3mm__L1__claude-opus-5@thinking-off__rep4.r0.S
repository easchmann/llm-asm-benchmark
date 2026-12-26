/* call-id: 504758 */
/* mm3: E = A*B ; F = C*D ; G = E*F   (all row-major, double precision) */

        .text

/* ---------------------------------------------------------------------------
   GEMM macro: computes  C = A * B  with
       A : M x K, row stride K
       B : K x N, row stride N
       C : M x N, row stride N
   Entry:  %r8=M  %r9=K  %r10=N  %r11=A  %rbx=B  %rbp=C
   Also requires the caller to store M at -16(%rsp) (shadow copy, since %r8
   is borrowed as a scratch index inside the k-loop).
   Clobbers: rax rcx rdx rsi rdi r8 r12 r13 r14 r15, all xmm/ymm.
   Micro-kernel: up to 4 rows x 8 columns, accumulators in ymm0..ymm7,
   with 4x4 and 4x1 column tails.  Pure AVX (vmulpd/vaddpd), no FMA, no AVX-512.
   --------------------------------------------------------------------------- */
        .macro  GEMM tag

        movq    %r9,  %r12
        shlq    $3,   %r12              /* lda bytes = K*8 */
        movq    %r10, %r13
        shlq    $3,   %r13              /* ldb/ldc bytes = N*8 */

        xorq    %r14, %r14              /* i = 0 */

.Lrowloop\tag:
        cmpq    %r8,  %r14
        jge     .Ldone\tag

        /* nr = min(4, M - i)  -> stored at -8(%rsp) */
        movq    %r8,  %rax
        subq    %r14, %rax
        cmpq    $4,   %rax
        jl      11f
        movq    $4,   %rax
11:     movq    %rax, -8(%rsp)

        /* row-block bases */
        movq    %r14, %rax
        imulq   %r12, %rax
        leaq    (%r11,%rax), %rsi       /* A + i*lda */
        movq    %r14, %rax
        imulq   %r13, %rax
        leaq    (%rbp,%rax), %rdi       /* C + i*ldc */

        xorq    %r15, %r15              /* j = 0 */

/* ---------------- nr x 8 ---------------- */
.Lcol8\tag:
        movq    %r10, %rax
        subq    %r15, %rax
        cmpq    $8,   %rax
        jl      .Lcol4\tag

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7

        leaq    (%rbx,%r15,8), %rcx     /* B + j */
        movq    %rsi, %rdx              /* A + i*lda */
        movq    %r9,  %rax              /* k count */

.Lk8\tag:
        vmovupd  0(%rcx), %ymm8
        vmovupd 32(%rcx), %ymm9

        vbroadcastsd 0(%rdx), %ymm10
        vmulpd  %ymm8,  %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0,  %ymm0
        vmulpd  %ymm9,  %ymm10, %ymm12
        vaddpd  %ymm12, %ymm1,  %ymm1

        cmpq    $2, -8(%rsp)
        jl      18f
        vbroadcastsd (%rdx,%r12), %ymm10
        vmulpd  %ymm8,  %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2,  %ymm2
        vmulpd  %ymm9,  %ymm10, %ymm12
        vaddpd  %ymm12, %ymm3,  %ymm3

        cmpq    $3, -8(%rsp)
        jl      18f
        leaq    (%r12,%r12), %r8
        vbroadcastsd (%rdx,%r8), %ymm10
        vmulpd  %ymm8,  %ymm10, %ymm11
        vaddpd  %ymm11, %ymm4,  %ymm4
        vmulpd  %ymm9,  %ymm10, %ymm12
        vaddpd  %ymm12, %ymm5,  %ymm5

        cmpq    $4, -8(%rsp)
        jl      17f
        addq    %r12, %r8
        vbroadcastsd (%rdx,%r8), %ymm10
        vmulpd  %ymm8,  %ymm10, %ymm11
        vaddpd  %ymm11, %ymm6,  %ymm6
        vmulpd  %ymm9,  %ymm10, %ymm12
        vaddpd  %ymm12, %ymm7,  %ymm7
17:     movq    -16(%rsp), %r8          /* restore M */
18:
        addq    $8,   %rdx
        addq    %r13, %rcx
        decq    %rax
        jnz     .Lk8\tag

        leaq    (%rdi,%r15,8), %rdx
        vmovupd %ymm0,  0(%rdx)
        vmovupd %ymm1, 32(%rdx)
        cmpq    $2, -8(%rsp)
        jl      19f
        addq    %r13, %rdx
        vmovupd %ymm2,  0(%rdx)
        vmovupd %ymm3, 32(%rdx)
        cmpq    $3, -8(%rsp)
        jl      19f
        addq    %r13, %rdx
        vmovupd %ymm4,  0(%rdx)
        vmovupd %ymm5, 32(%rdx)
        cmpq    $4, -8(%rsp)
        jl      19f
        addq    %r13, %rdx
        vmovupd %ymm6,  0(%rdx)
        vmovupd %ymm7, 32(%rdx)
19:
        addq    $8,   %r15
        jmp     .Lcol8\tag

/* ---------------- nr x 4 ---------------- */
.Lcol4\tag:
        movq    %r10, %rax
        subq    %r15, %rax
        cmpq    $4,   %rax
        jl      .Lcol1\tag

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm6, %ymm6, %ymm6

        leaq    (%rbx,%r15,8), %rcx
        movq    %rsi, %rdx
        movq    %r9,  %rax

.Lk4\tag:
        vmovupd (%rcx), %ymm8

        vbroadcastsd 0(%rdx), %ymm10
        vmulpd  %ymm8,  %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0,  %ymm0

        cmpq    $2, -8(%rsp)
        jl      28f
        vbroadcastsd (%rdx,%r12), %ymm10
        vmulpd  %ymm8,  %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2,  %ymm2

        cmpq    $3, -8(%rsp)
        jl      28f
        leaq    (%r12,%r12), %r8
        vbroadcastsd (%rdx,%r8), %ymm10
        vmulpd  %ymm8,  %ymm10, %ymm11
        vaddpd  %ymm11, %ymm4,  %ymm4

        cmpq    $4, -8(%rsp)
        jl      27f
        addq    %r12, %r8
        vbroadcastsd (%rdx,%r8), %ymm10
        vmulpd  %ymm8,  %ymm10, %ymm11
        vaddpd  %ymm11, %ymm6,  %ymm6
27:     movq    -16(%rsp), %r8
28:
        addq    $8,   %rdx
        addq    %r13, %rcx
        decq    %rax
        jnz     .Lk4\tag

        leaq    (%rdi,%r15,8), %rdx
        vmovupd %ymm0, (%rdx)
        cmpq    $2, -8(%rsp)
        jl      29f
        addq    %r13, %rdx
        vmovupd %ymm2, (%rdx)
        cmpq    $3, -8(%rsp)
        jl      29f
        addq    %r13, %rdx
        vmovupd %ymm4, (%rdx)
        cmpq    $4, -8(%rsp)
        jl      29f
        addq    %r13, %rdx
        vmovupd %ymm6, (%rdx)
29:
        addq    $4,   %r15
        jmp     .Lcol4\tag

/* ---------------- nr x 1 (scalar tail) ---------------- */
.Lcol1\tag:
        cmpq    %r10, %r15
        jge     .Lrownext\tag

        vxorpd  %xmm0, %xmm0, %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        vxorpd  %xmm4, %xmm4, %xmm4
        vxorpd  %xmm6, %xmm6, %xmm6

        leaq    (%rbx,%r15,8), %rcx
        movq    %rsi, %rdx
        movq    %r9,  %rax

.Lk1\tag:
        vmovsd  (%rcx), %xmm8

        vmovsd  0(%rdx), %xmm10
        vmulsd  %xmm8,  %xmm10, %xmm11
        vaddsd  %xmm11, %xmm0,  %xmm0

        cmpq    $2, -8(%rsp)
        jl      38f
        vmovsd  (%rdx,%r12), %xmm10
        vmulsd  %xmm8,  %xmm10, %xmm11
        vaddsd  %xmm11, %xmm2,  %xmm2

        cmpq    $3, -8(%rsp)
        jl      38f
        leaq    (%r12,%r12), %r8
        vmovsd  (%rdx,%r8), %xmm10
        vmulsd  %xmm8,  %xmm10, %xmm11
        vaddsd  %xmm11, %xmm4,  %xmm4

        cmpq    $4, -8(%rsp)
        jl      37f
        addq    %r12, %r8
        vmovsd  (%rdx,%r8), %xmm10
        vmulsd  %xmm8,  %xmm10, %xmm11
        vaddsd  %xmm11, %xmm6,  %xmm6
37:     movq    -16(%rsp), %r8
38:
        addq    $8,   %rdx
        addq    %r13, %rcx
        decq    %rax
        jnz     .Lk1\tag

        leaq    (%rdi,%r15,8), %rdx
        vmovsd  %xmm0, (%rdx)
        cmpq    $2, -8(%rsp)
        jl      39f
        addq    %r13, %rdx
        vmovsd  %xmm2, (%rdx)
        cmpq    $3, -8(%rsp)
        jl      39f
        addq    %r13, %rdx
        vmovsd  %xmm4, (%rdx)
        cmpq    $4, -8(%rsp)
        jl      39f
        addq    %r13, %rdx
        vmovsd  %xmm6, (%rdx)
39:
        incq    %r15
        jmp     .Lcol1\tag

.Lrownext\tag:
        addq    -8(%rsp), %r14
        jmp     .Lrowloop\tag

.Ldone\tag:
        .endm

/* ---------------------------------------------------------------------------
   void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
            const double *A, const double *B, double *F,
            const double *C, const double *D, double *G)

   rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
   stack (at entry): 8=A 16=B 24=F 32=C 40=D 48=G
   --------------------------------------------------------------------------- */
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15                    /* 6 pushes = 48 bytes */
        subq    $152, %rsp              /* frame; -8/-16(%rsp) scratch stays inside
                                           the 128-byte red zone, which is safe
                                           because we never call anything        */

        /* incoming stack args now live at 48+152 = 200 + offset */
        movq    %rdi,  0(%rsp)          /* ni */
        movq    %rsi,  8(%rsp)          /* nj */
        movq    %rdx, 16(%rsp)          /* nk */
        movq    %rcx, 24(%rsp)          /* nl */
        movq    %r8,  32(%rsp)          /* nm */
        movq    %r9,  40(%rsp)          /* E  */

        movq    208(%rsp), %rax         /* A */
        movq    %rax,  48(%rsp)
        movq    216(%rsp), %rax         /* B */
        movq    %rax,  56(%rsp)
        movq    224(%rsp), %rax         /* F */
        movq    %rax,  64(%rsp)
        movq    232(%rsp), %rax         /* C */
        movq    %rax,  72(%rsp)
        movq    240(%rsp), %rax         /* D */
        movq    %rax,  80(%rsp)
        movq    248(%rsp), %rax         /* G */
        movq    %rax,  88(%rsp)

/* -------- E(ni x nj) = A(ni x nk) * B(nk x nj) -------- */
        movq     0(%rsp), %r8
        movq    16(%rsp), %r9
        movq     8(%rsp), %r10
        movq    48(%rsp), %r11
        movq    56(%rsp), %rbx
        movq    40(%rsp), %rbp
        movq    %r8, -16(%rsp)
        GEMM    1

/* -------- F(nj x nl) = C(nj x nm) * D(nm x nl) -------- */
        movq     8(%rsp), %r8
        movq    32(%rsp), %r9
        movq    24(%rsp), %r10
        movq    72(%rsp), %r11
        movq    80(%rsp), %rbx
        movq    64(%rsp), %rbp
        movq    %r8, -16(%rsp)
        GEMM    2

/* -------- G(ni x nl) = E(ni x nj) * F(nj x nl) -------- */
        movq     0(%rsp), %r8
        movq     8(%rsp), %r9
        movq    24(%rsp), %r10
        movq    40(%rsp), %r11
        movq    64(%rsp), %rbx
        movq    88(%rsp), %rbp
        movq    %r8, -16(%rsp)
        GEMM    3

        vzeroupper
        addq    $152, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret

        .size   mm3, .-mm3
        .section .note.GNU-stack,"",@progbits
