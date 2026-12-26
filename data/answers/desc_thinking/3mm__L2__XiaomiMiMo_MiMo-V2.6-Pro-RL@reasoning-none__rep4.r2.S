/*
 * mm3
 *   G = (A * B) * (C * D)
 *   A: ni x nk   B: nk x nj    -> E = A*B  : ni x nj
 *   C: nj x nm   D: nm x nl    -> F = C*D  : nj x nl
 *   E: ni x nj   F: nj x nl    -> G = E*F  : ni x nl
 *
 * Row-major double arrays. System V AMD64 ABI.
 */

        .text
        .p2align 4
        .globl  mm3
        .type   mm3, @function
mm3:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* 5 pushes + 8 (rbp) = 48. Need 16-byte alignment of rsp.
           Subtract 112 to give 160 total -> aligned, plus room for
           outgoing args & locals. */
        sub     $112, %rsp

        /* Locals */
        movq    %rdi, -0x30(%rbp)        /* ni */
        movq    %rsi, -0x38(%rbp)        /* nj */
        movq    %rdx, -0x40(%rbp)        /* nk */
        movq    %rcx, -0x48(%rbp)        /* nl */
        movq    %r8,  -0x50(%rbp)        /* nm */
        movq    %r9,  -0x58(%rbp)        /* E */

        /* Stack args (defined by caller):
             16(%rbp)=A, 24(%rbp)=B, 32(%rbp)=F,
             40(%rbp)=C, 48(%rbp)=D, 56(%rbp)=G  */

        /* ---------------- PHASE 1: F = C * D  (nj x nl) ---------------- */
        movq    -0x38(%rbp), %r12        /* r12 = nj */
        movq    -0x48(%rbp), %r13        /* r13 = nl */
        movq    -0x50(%rbp), %r14        /* r14 = nm */
        movq    40(%rbp), %rax           /* C */
        movq    48(%rbp), %rdx           /* D */
        movq    32(%rbp), %rsi           /* F */

        xorq    %rbx, %rbx               /* i = 0 */
.L1_i:
        cmpq    %r12, %rbx
        jge     .L1_done

        /* &C[i][0] = C + i*nm*8 */
        movq    %rbx, %r8
        imulq   %r14, %r8
        leaq    (%rax,%r8,8), %r8

        xorq    %r9, %r9                 /* j = 0 */
.L1_j:
        cmpq    %r13, %r9
        jge     .L1_j_done

        /* &D[j][0] = D + j*nl*8 */
        movq    %r9, %r10
        imulq   %r13, %r10
        leaq    (%rdx,%r10,8), %r15

        vpxor   %ymm0, %ymm0, %ymm0
        xorq    %r10, %r10
.L1_k:
        cmpq    %r14, %r10
        jge     .L1_k_done

        movq    %r14, %rcx
        subq    %r10, %rcx
        cmpq    $4, %rcx
        jl      .L1_k_scalar

        vmovupd (%r8,%r10,8),  %ymm1
        vmovupd (%r15,%r10,8), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $4, %r10
        jmp     .L1_k

.L1_k_scalar:
        vmovsd  (%r8,%r10,8),  %xmm1
        vmovsd  (%r15,%r10,8), %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $1, %r10
        jmp     .L1_k

.L1_k_done:
        /* reduce ymm0 low 64-bit (after horizontal add) */
        vextractf128 $1, %ymm0, %xmm5
        vaddpd  %xmm5, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        /* F[i][j] = F + (i*nl + j)*8 */
        movq    %rbx, %rcx
        imulq   %r13, %rcx
        addq    %r9, %rcx
        vmovsd  %xmm0, (%rsi,%rcx,8)

        incq    %r9
        jmp     .L1_j

.L1_j_done:
        incq    %rbx
        jmp     .L1_i

.L1_done:
        vzeroupper

        /* ---------------- PHASE 2: E = A * B  (ni x nj) ---------------- */
        movq    -0x30(%rbp), %r12        /* ni */
        movq    -0x38(%rbp), %r13        /* nj */
        movq    -0x40(%rbp), %r14        /* nk */
        movq    16(%rbp),  %rax          /* A */
        movq    24(%rbp),  %rdx          /* B */
        movq    -0x58(%rbp), %rsi        /* E */

        xorq    %rbx, %rbx
.L2_i:
        cmpq    %r12, %rbx
        jge     .L2_done

        movq    %rbx, %r8
        imulq   %r14, %r8
        leaq    (%rax,%r8,8), %r8

        xorq    %r9, %r9
.L2_j:
        cmpq    %r13, %r9
        jge     .L2_j_done

        movq    %r9, %r10
        imulq   %r13, %r10              /* B is nk x nj -> row j has stride nj: wrong? B[j] is row k=j? */
        /* Actually we need &B[k][j] for k w/ stride nj. */
        /* We'll instead handle it in inner loop. */
        movq    %rbx, %r10              /* reuse */
        xorq    %r10, %r10

        vpxor   %ymm0, %ymm0, %ymm0
.L2_k:
        cmpq    %r14, %r10
        jge     .L2_k_done

        /* B[k][j] = B + (k*nj + j)*8 */
        movq    %r10, %rcx
        imulq   %r13, %rcx
        addq    %r9, %rcx

        vmovsd  (%r8,%r10,8),  %xmm1    /* A[i][k] */
        vmovsd  (%rdx,%rcx,8), %xmm2    /* B[k][j] */
        vmulsd  %xmm2, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0

        addq    $1, %r10
        jmp     .L2_k

.L2_k_done:
        /* Accumulator lives in lo 64 bits of xmm0 plus garbage; 
           we used only lo qword throughout so no reduction needed 
           except to be safe: */
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        movq    %rbx, %rcx
        imulq   %r13, %rcx
        addq    %r9, %rcx
        vmovsd  %xmm0, (%rsi,%rcx,8)

        incq    %r9
        jmp     .L2_j

.L2_j_done:
        incq    %rbx
        jmp     .L2_i

.L2_done:
        vzeroupper

        /* ---------------- PHASE 3: G = E * F  (ni x nl) ---------------- */
        movq    -0x30(%rbp), %r12        /* ni */
        movq    -0x38(%rbp), %r13        /* nj */
        movq    -0x48(%rbp), %r14        /* nl */
        movq    -0x58(%rbp), %rax        /* E */
        movq    32(%rbp),    %rdx        /* F */
        movq    56(%rbp),    %rsi        /* G */

        xorq    %rbx, %rbx
.L3_i:
        cmpq    %r12, %rbx
        jge     .L3_done

        /* &E[i][0] = E + (i*nj)*8 */
        movq    %rbx, %r8
        imulq   %r13, %r8
        leaq    (%rax,%r8,8), %r8

        xorq    %r9, %r9                 /* j = 0, column of F/G */
.L3_j:
        cmpq    %r14, %r9
        jge     .L3_j_done

        /* Walk F[k][j] with stride nl in k:  addr = F + (k*nl + j)*8 */
        vpxor   %xmm0, %xmm0, %xmm0
        xorq    %r10, %r10               /* k = 0 */
.L3_k:
        cmpq    %r13, %r10
        jge     .L3_k_done

        vmovsd  (%r8,%r10,8), %xmm1      /* E[i][k] */
        movq    %r10, %rcx
        imulq   %r14, %rcx               /* k * nl */
        addq    %r9, %rcx                /* + j */
        vmovsd  (%rdx,%rcx,8), %xmm2     /* F[k][j] */
        vmulsd  %xmm2, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $1, %r10
        jmp     .L3_k

.L3_k_done:
        /* Accumulator now lives entirely in lo 64 bits of xmm0 */
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0

        movq    %rbx, %rcx
        imulq   %r14, %rcx
        addq    %r9, %rcx
        vmovsd  %xmm0, (%rsi,%rcx,8)

        incq    %r9
        jmp     .L3_j

.L3_j_done:
        incq    %rbx
        jmp     .L3_i

.L3_done:
        vzeroupper

        addq    $112, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   mm3, .-mm3
