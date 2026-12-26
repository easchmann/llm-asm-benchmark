/*
  void mm2(long ni, long nj, long nk, long nl,
           double alpha, double beta,
           double *tmp, const double *A, const double *B, const double *C, double *D);

  Computes: D = alpha*(A*B)*C + beta*D
  All matrices stored row-major.
  tmp is ni x nj scratch space.
*/

    .text
    .globl mm2
    .p2align 4

    /*
      System V x86-64 calling convention:
        rdi = ni
        rsi = nj
        rdx = nk
        rcx = nl
        xmm0 = alpha
        xmm1 = beta
        Stack (from original rsp):
          +48: tmp
          +56: A
          +64: B
          +72: C
          +80: D
    */

mm2:
    /* Save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
      Current rsp = orig_rsp - 48
      So original stack args are at:
        tmp = [rsp+96]  (48+48)
        A   = [rsp+104] (48+56)
        B   = [rsp+112] (48+64)
        C   = [rsp+120] (48+72)
        D   = [rsp+128] (48+80)
    */

    /* Load arguments into registers */
    movq    %rdi, %r10          /* r10 = ni */
    movq    %rsi, %r8           /* r8  = nj */
    movq    %rdx, %r9           /* r9  = nk */
    movq    %rcx, %r11          /* r11 = nl */

    movq    96(%rsp), %r12      /* r12 = tmp */
    movq    104(%rsp), %r13     /* r13 = A */
    movq    112(%rsp), %r14     /* r14 = B */
    movq    120(%rsp), %r15     /* r15 = C */
    movq    128(%rsp), %rbx     /* rbx = D */

    /* Save alpha and beta */
    vmovsd  %xmm0, %xmm2        /* xmm2 = alpha */
    vmovsd  %xmm1, %xmm3        /* xmm3 = beta */

    /* Compute strides and store on stack */
    movq    %r9, %rax
    salq    $3, %rax
    movq    %rax, -8(%rsp)      /* [rsp-8] = strideA = nk*8 */

    movq    %r8, %rax
    salq    $3, %rax
    movq    %rax, -16(%rsp)     /* [rsp-16] = strideB = nj*8 */

    movq    %r11, %rax
    salq    $3, %rax
    movq    %rax, -24(%rsp)     /* [rsp-24] = strideC = nl*8 */

    /* ================================================================ */
    /* STEP 1: tmp = A * B                                              */
    /* tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]                  */
    /* ================================================================ */

    xorq    %r14, %r14          /* i = 0, use r14 as i counter */
.L_s1_i_loop:
    cmpq    %r14, %r10
    jge     .L_s1_done

    /* rowA = A + i * strideA */
    movq    %r14, %rax
    imulq   -8(%rsp), %rax
    lea     (%r13, %rax), %rax  /* rax = rowA */

    /* rowTmp = tmp + i * strideB */
    movq    %r14, %rdx
    imulq   -16(%rsp), %rdx
    lea     (%r12, %rdx), %rdx  /* rdx = rowTmp */

    /* j loop */
    xorq    %rsi, %rsi          /* j = 0 */
.L_s1_j_loop:
    cmpq    %rsi, %r8
    jge     .L_s1_next_i

    /* acc = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* pA = rowA */
    movq    %rax, %r11          /* r11 = pA (was nl, save nl) */
    movq    %r11, -32(%rsp)     /* Save nl */

    /* pB = B + j * 8 */
    lea     (%r15, %rsi, 8), %r11  /* r11 = pB, but we just saved nl. Use different reg */
    /* Let me use rcx for pB */
    lea     (%r15, %rsi, 8), %rcx  /* rcx = pB */

    /* k loop */
    movq    %r9, %rax           /* rax = k counter */
.L_s1_k_loop:
    testq   %rax, %rax
    jle     .L_s1_store

    vmovsd  (%rax), %xmm1       /* Wait, rax is k counter, not pA. */

    /* I'm confusing myself. Let me use:
       r11 = pA
       rcx = pB
       rax = k counter
    */

    /* Redo: */
    movq    %r11, -32(%rsp)     /* Save nl (already saved) */
    movq    %rax, %r11          /* r11 = pA */
    lea     (%r15, %rsi, 8), %rcx  /* rcx = pB */
    movq    %r9, %rax           /* rax = k counter */
.L_s1_k_loop_v2:
    testq   %rax, %rax
    jle     .L_s1_store_v2

    vmovsd  (%r11), %xmm1       /* A[i][k] */
    vmovsd  (%rcx), %xmm4       /* B[k][j] */
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    $8, %r11            /* pA += 8 */
    addq    -16(%rsp), %rcx     /* pB += strideB */
    decq    %rax
    jmp     .L_s1_k_loop_v2

.L_s1_store_v2:
    /* Store acc to rowTmp + j*8 */
    lea     (%rdx, %rsi, 8), %rax
    vmovsd  %xmm0, (%rax)

    incq    %rsi
    jmp     .L_s1_j_loop

.L_s1_next_i:
    movq    -32(%rsp), %r11     /* Restore nl */
    incq    %r14
    jmp     .L_s1_i_loop

.L_s1_done:
    /* ================================================================ */
    /* STEP 2: D = alpha * (tmp * C) + beta * D                        */
    /* D[i][l] = alpha * (sum_{j=0}^{nj-1} tmp[i][j] * C[j][l]) + beta * D[i][l] */
    /* ================================================================ */

    xorq    %r14, %r14          /* i = 0 */
.L_s2_i_loop:
    cmpq    %r14, %r10
    jge     .L_done

    /* rowTmp = tmp + i * strideB */
    movq    %r14, %rax
    imulq   -16(%rsp), %rax
    lea     (%r12, %rax), %rax  /* rax = rowTmp */

    /* rowD = D + i * strideC */
    movq    %r14, %rdx
    imulq   -24(%rsp), %rdx
    lea     (%rbx, %rdx), %rdx  /* rdx = rowD */

    /* l loop */
    xorq    %rsi, %rsi          /* l = 0 */
.L_s2_l_loop:
    cmpq    %rsi, %r11
    jge     .L_s2_next_i

    /* old = D[i][l] */
    lea     (%rdx, %rsi, 8), %rax
    vmovsd  (%rax), %xmm0       /* xmm0 = old */

    /* acc = 0 */
    vxorpd  %xmm1, %xmm1, %xmm1

    /* pTmp = rowTmp */
    movq    %rax, %r11          /* Wait, r11 is nl. Let me use different reg */
    movq    %rax, -40(%rsp)     /* Save pTmp (wait, rax is pD, not pTmp) */

    /* Let me reload rowTmp: */
    movq    %r14, %rax
    imulq   -16(%rsp), %rax
    lea     (%r12, %rax), %rax  /* rax = rowTmp */
    movq    %rax, -40(%rsp)     /* Save rowTmp */

    /* pC = C + l*8 */
    lea     (%r15, %rsi, 8), %rcx  /* rcx = pC */

    /* j loop */
    xorq    %rdx, %rdx          /* j = 0 */
.L_s2_j_loop:
    cmpq    %rdx, %r8
    jge     .L_s2_finish_l

    vmovsd  -40(%rsp), %rax     /* Load rowTmp */
    vmovsd  (%rax, %rdx, 8), %xmm4  /* tmp[i][j] */
    vmovsd  (%rcx), %xmm5       /* C[j][l] */

    /* acc += tmp[i][j] * C[j][l] */
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    addq    -24(%rsp), %rcx     /* pC += strideC */

    incq    %rdx
    jmp     .L_s2_j_loop

.L_s2_finish_l:
    /* D[i][l] = alpha * acc + beta * old */
    /* xmm1 = acc, xmm0 = old, xmm2 = alpha, xmm3 = beta */
    vmulsd  %xmm2, %xmm1, %xmm1   /* alpha * acc */
    vmulsd  %xmm3, %xmm0, %xmm0   /* beta * old */
    vaddsd  %xmm0, %xmm1, %xmm1   /* alpha*acc + beta*old */

    /* Store to D[i][l] */
    /* Recompute address: */
    movq    %r14, %rax
    imulq   -24(%rsp), %rax
    lea     (%rbx, %rax), %rax  /* rax = rowD */
    lea     (%rax, %rsi, 8), %rax
    vmovsd  %xmm1, (%rax)

    incq    %rsi
    jmp     .L_s2_l_loop

.L_s2_next_i:
    incq    %r14
    jmp     .L_s2_i_loop

.L_done:
    vzeroupper
    addq    $0, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
