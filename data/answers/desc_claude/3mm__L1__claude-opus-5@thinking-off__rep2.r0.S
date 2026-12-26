/* mm3: E = A*B ; F = C*D ; G = E*F   (row-major, double precision)
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D,
 *          double *G)
 *
 * register args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 * stack args (from %rbp): 16=A 24=B 32=F 40=C 48=D 56=G
 *
 * local frame (offsets from %rbp)
 *   -8 .. -40 : saved rbx,r12,r13,r14,r15
 *  -48 : ni        -56 : nj        -64 : nl       -72 : nm
 *  -80 : E         -88 : Dst base  -96 : lda_b   -104 : ldb_b
 * -112 : L row ptr -120: Dst row ptr
 * -128 : rows remaining            -136 : j limit
 */

    .text
    .globl  mm3
    .type   mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $104, %rsp

    movq    %rdi, -48(%rbp)         /* ni */
    movq    %rsi, -56(%rbp)         /* nj */
    movq    %rcx, -64(%rbp)         /* nl */
    movq    %r8,  -72(%rbp)         /* nm */
    movq    %r9,  -80(%rbp)         /* E  */

    /* ---- E (ni x nj) = A (ni x nk) * B (nk x nj) ---- */
    movq    %rdi, %rbx              /* M = ni */
    movq    %rsi, %r12              /* N = nj */
    movq    %rdx, %r13              /* K = nk */
    movq    16(%rbp), %r14          /* L = A  */
    movq    24(%rbp), %r15          /* R = B  */
    movq    %r9, -88(%rbp)          /* Dst = E */
    call    .Lgemm

    /* ---- F (nj x nl) = C (nj x nm) * D (nm x nl) ---- */
    movq    -56(%rbp), %rbx         /* M = nj */
    movq    -64(%rbp), %r12         /* N = nl */
    movq    -72(%rbp), %r13         /* K = nm */
    movq    40(%rbp), %r14          /* L = C  */
    movq    48(%rbp), %r15          /* R = D  */
    movq    32(%rbp), %rax          /* Dst = F */
    movq    %rax, -88(%rbp)
    call    .Lgemm

    /* ---- G (ni x nl) = E (ni x nj) * F (nj x nl) ---- */
    movq    -48(%rbp), %rbx         /* M = ni */
    movq    -64(%rbp), %r12         /* N = nl */
    movq    -56(%rbp), %r13         /* K = nj */
    movq    -80(%rbp), %r14         /* L = E  */
    movq    32(%rbp), %r15          /* R = F  */
    movq    56(%rbp), %rax          /* Dst = G */
    movq    %rax, -88(%rbp)
    call    .Lgemm

    vzeroupper
    addq    $104, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/* ==================================================================
 * .Lgemm : internal helper (local label in the same file)
 *
 *   Dst[i][j] = sum_k L[i][k] * R[k][j]
 *
 *   in: %rbx = M, %r12 = N, %r13 = K
 *       %r14 = L (M x K), %r15 = R (K x N), -88(%rbp) = Dst (M x N)
 *
 *   loop order i-k-j, accumulators kept in ymm registers.
 *   main kernel: 4 rows x 8 columns; cleanup: 4x1, 1x16, 1x4, 1x1.
 *   preserves rbx, r12-r15, rbp.
 * ================================================================== */
.Lgemm:
    leaq    0(,%r13,8), %rax        /* lda_b  = K*8 */
    movq    %rax, -96(%rbp)
    leaq    0(,%r12,8), %rax        /* ldb_b  = lddst_b = N*8 */
    movq    %rax, -104(%rbp)

    movq    %r14, -112(%rbp)        /* L   row pointer */
    movq    -88(%rbp), %rax
    movq    %rax, -120(%rbp)        /* Dst row pointer */
    movq    %rbx, -128(%rbp)        /* rows remaining */

.Lrow_loop:
    movq    -128(%rbp), %rax
    testq   %rax, %rax
    jle     .Lgemm_done
    cmpq    $4, %rax
    jl      .Lrow1

/* ------------------- 4 rows at a time ------------------- */
    movq    -112(%rbp), %rsi        /* L row 0 */
    movq    -104(%rbp), %r10        /* ldb_b */
    movq    -96(%rbp), %r11         /* lda_b */

    movq    %r12, %rax
    andq    $-8, %rax
    movq    %rax, -136(%rbp)        /* 8-column limit */
    xorq    %rdx, %rdx              /* j = 0 */

.L4_j8:
    cmpq    -136(%rbp), %rdx
    jge     .L4_j1

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7

    leaq    (%r15,%rdx,8), %rcx     /* R + j */
    movq    %rsi, %r8               /* L + 0 */
    movq    %r13, %rax              /* k count */

.L4_k8:
    vmovupd (%rcx), %ymm12
    vmovupd 32(%rcx), %ymm13

    vbroadcastsd (%r8), %ymm8
    vmulpd  %ymm12, %ymm8, %ymm14
    vaddpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm8, %ymm15
    vaddpd  %ymm15, %ymm1, %ymm1

    vbroadcastsd (%r8,%r11), %ymm9
    vmulpd  %ymm12, %ymm9, %ymm14
    vaddpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm9, %ymm15
    vaddpd  %ymm15, %ymm3, %ymm3

    leaq    (%r8,%r11,2), %rdi
    vbroadcastsd (%rdi), %ymm10
    vmulpd  %ymm12, %ymm10, %ymm14
    vaddpd  %ymm14, %ymm4, %ymm4
    vmulpd  %ymm13, %ymm10, %ymm15
    vaddpd  %ymm15, %ymm5, %ymm5

    vbroadcastsd (%rdi,%r11), %ymm11
    vmulpd  %ymm12, %ymm11, %ymm14
    vaddpd  %ymm14, %ymm6, %ymm6
    vmulpd  %ymm13, %ymm11, %ymm15
    vaddpd  %ymm15, %ymm7, %ymm7

    addq    $8, %r8
    addq    %r10, %rcx
    decq    %rax
    jnz     .L4_k8

    movq    -120(%rbp), %rdi
    leaq    (%rdi,%rdx,8), %rdi
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    addq    %r10, %rdi
    vmovupd %ymm2, (%rdi)
    vmovupd %ymm3, 32(%rdi)
    addq    %r10, %rdi
    vmovupd %ymm4, (%rdi)
    vmovupd %ymm5, 32(%rdi)
    addq    %r10, %rdi
    vmovupd %ymm6, (%rdi)
    vmovupd %ymm7, 32(%rdi)

    addq    $8, %rdx
    jmp     .L4_j8

/* leftover columns (<8) of the 4-row block, one column at a time */
.L4_j1:
    cmpq    %r12, %rdx
    jge     .L4_done

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm4, %xmm4, %xmm4
    vxorpd  %xmm6, %xmm6, %xmm6

    leaq    (%r15,%rdx,8), %rcx
    movq    %rsi, %r8
    movq    %r13, %rax

.L4_k1:
    vmovsd  (%rcx), %xmm12

    vmovsd  (%r8), %xmm8
    vmulsd  %xmm12, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0

    vmovsd  (%r8,%r11), %xmm9
    vmulsd  %xmm12, %xmm9, %xmm9
    vaddsd  %xmm9, %xmm2, %xmm2

    leaq    (%r8,%r11,2), %rdi
    vmovsd  (%rdi), %xmm10
    vmulsd  %xmm12, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm4, %xmm4

    vmovsd  (%rdi,%r11), %xmm11
    vmulsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm11, %xmm6, %xmm6

    addq    $8, %r8
    addq    %r10, %rcx
    decq    %rax
    jnz     .L4_k1

    movq    -120(%rbp), %rdi
    leaq    (%rdi,%rdx,8), %rdi
    vmovsd  %xmm0, (%rdi)
    addq    %r10, %rdi
    vmovsd  %xmm2, (%rdi)
    addq    %r10, %rdi
    vmovsd  %xmm4, (%rdi)
    addq    %r10, %rdi
    vmovsd  %xmm6, (%rdi)

    incq    %rdx
    jmp     .L4_j1

.L4_done:
    movq    -96(%rbp), %r11
    movq    -104(%rbp), %r10
    movq    -112(%rbp), %rax
    leaq    (%rax,%r11,4), %rax
    movq    %rax, -112(%rbp)
    movq    -120(%rbp), %rax
    leaq    (%rax,%r10,4), %rax
    movq    %rax, -120(%rbp)
    subq    $4, -128(%rbp)
    jmp     .Lrow_loop

/* ------------------- single row ------------------- */
.Lrow1:
    movq    -112(%rbp), %rsi        /* L row */
    movq    -104(%rbp), %r10        /* ldb_b */

    movq    %r12, %rax
    andq    $-16, %rax
    movq    %rax, -136(%rbp)
    xorq    %rdx, %rdx

.L1_j16:
    cmpq    -136(%rbp), %rdx
    jge     .L1_j4s

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    leaq    (%r15,%rdx,8), %rcx
    movq    %rsi, %r8
    movq    %r13, %rax

.L1_k16:
    vbroadcastsd (%r8), %ymm8
    vmovupd (%rcx), %ymm12
    vmovupd 32(%rcx), %ymm13
    vmovupd 64(%rcx), %ymm14
    vmovupd 96(%rcx), %ymm15
    vmulpd  %ymm12, %ymm8, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm8, %ymm13
    vaddpd  %ymm13, %ymm1, %ymm1
    vmulpd  %ymm14, %ymm8, %ymm14
    vaddpd  %ymm14, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm8, %ymm15
    vaddpd  %ymm15, %ymm3, %ymm3
    addq    $8, %r8
    addq    %r10, %rcx
    decq    %rax
    jnz     .L1_k16

    movq    -120(%rbp), %rdi
    leaq    (%rdi,%rdx,8), %rdi
    vmovupd %ymm0, (%rdi)
    vmovupd %ymm1, 32(%rdi)
    vmovupd %ymm2, 64(%rdi)
    vmovupd %ymm3, 96(%rdi)

    addq    $16, %rdx
    jmp     .L1_j16

.L1_j4s:
    movq    %r12, %rax
    andq    $-4, %rax
    movq    %rax, -136(%rbp)

.L1_j4:
    cmpq    -136(%rbp), %rdx
    jge     .L1_j1

    vxorpd  %ymm0, %ymm0, %ymm0
    leaq    (%r15,%rdx,8), %rcx
    movq    %rsi, %r8
    movq    %r13, %rax

.L1_k4:
    vbroadcastsd (%r8), %ymm8
    vmovupd (%rcx), %ymm12
    vmulpd  %ymm12, %ymm8, %ymm12
    vaddpd  %ymm12, %ymm0, %ymm0
    addq    $8, %r8
    addq    %r10, %rcx
    decq    %rax
    jnz     .L1_k4

    movq    -120(%rbp), %rdi
    leaq    (%rdi,%rdx,8), %rdi
    vmovupd %ymm0, (%rdi)

    addq    $4, %rdx
    jmp     .L1_j4

.L1_j1:
    cmpq    %r12, %rdx
    jge     .L1_done

    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    (%r15,%rdx,8), %rcx
    movq    %rsi, %r8
    movq    %r13, %rax

.L1_k1:
    vmovsd  (%r8), %xmm8
    vmulsd  (%rcx), %xmm8, %xmm8
    vaddsd  %xmm8, %xmm0, %xmm0
    addq    $8, %r8
    addq    %r10, %rcx
    decq    %rax
    jnz     .L1_k1

    movq    -120(%rbp), %rdi
    leaq    (%rdi,%rdx,8), %rdi
    vmovsd  %xmm0, (%rdi)

    incq    %rdx
    jmp     .L1_j1

.L1_done:
    movq    -96(%rbp), %r11
    movq    -104(%rbp), %r10
    movq    -112(%rbp), %rax
    addq    %r11, %rax
    movq    %rax, -112(%rbp)
    movq    -120(%rbp), %rax
    addq    %r10, %rax
    movq    %rax, -120(%rbp)
    decq    -128(%rbp)
    jmp     .Lrow_loop

.Lgemm_done:
    ret

    .size   mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
