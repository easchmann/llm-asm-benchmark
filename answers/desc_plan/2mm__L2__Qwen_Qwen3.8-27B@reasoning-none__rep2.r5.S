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
        Stack (from original rsp, before any push):
          +8:  tmp
          +16: A
          +24: B
          +32: C
          +40: D
    */

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp          /* space for temporary values */

    /*
      After pushes (6*8=48) and subq 48, total adjustment = 96
      So original stack args are at:
        tmp = [rsp+96+8]  = [rsp+104]
        A   = [rsp+96+16] = [rsp+112]
        B   = [rsp+96+24] = [rsp+120]
        C   = [rsp+96+32] = [rsp+128]
        D   = [rsp+96+40] = [rsp+136]
    */

    /* Save sizes */
    movq    %rdi, %r10          /* r10 = ni */
    movq    %rsi, %r8           /* r8  = nj */
    movq    %rdx, %r9           /* r9  = nk */
    movq    %rcx, %r11          /* r11 = nl */

    /* Load pointers */
    movq    104(%rsp), %r12     /* r12 = tmp */
    movq    112(%rsp), %r13     /* r13 = A */
    movq    120(%rsp), %r14     /* r14 = B */
    movq    128(%rsp), %r15     /* r15 = C */
    movq    136(%rsp), %rbx     /* rbx = D */

    /* Save alpha and beta */
    movsd   %xmm0, %xmm2        /* xmm2 = alpha */
    movsd   %xmm1, %xmm3        /* xmm3 = beta */

    /* Compute strides (bytes) and store in memory for later use */
    movq    %r9, %rax
    shlq    $3, %rax
    movq    %rax, -8(%rsp)      /* strideA = nk*8 */

    movq    %r8, %rax
    shlq    $3, %rax
    movq    %rax, -16(%rsp)     /* strideB = nj*8 */

    movq    %r11, %rax
    shlq    $3, %rax
    movq    %rax, -24(%rsp)     /* strideC = nl*8 */

    /* ================================================================ */
    /* STEP 1: tmp = A * B                                              */
    /* tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]                  */
    /* Then multiply by alpha and store to tmp                          */
    /* ================================================================ */

    xorq    %rax, %rax          /* i = 0 */
.L_s1_i_loop:
    cmpq    %r10, %rax
    jge     .L_s1_done

    /* rowA = A + i * strideA */
    movq    %rax, %rcx
    imulq   -8(%rsp), %rcx
    lea     (%r13, %rcx), %rcx  /* rcx = rowA pointer */

    /* rowTmp = tmp + i * strideB */
    movq    %rax, %rdx
    imulq   -16(%rsp), %rdx
    lea     (%r12, %rdx), %rdx  /* rdx = rowTmp pointer */

    /* j loop */
    xorq    %rdx, %rdx          /* j = 0 */
.L_s1_j_loop:
    cmpq    %r8, %rdx
    jge     .L_s1_next_i

    /* pA = rowA, pB = B + j*8 */
    movq    %rcx, %rsi          /* rsi = pA */
    lea     (%r14, %rdx, 8), %r11  /* r11 = pB */

    /* k loop: acc = 0 */
    xorpd   %xmm0, %xmm0
    movq    %r9, %rax           /* k counter */
.L_s1_k_loop:
    testq   %rax, %rax
    jle     .L_s1_store

    movsd   (%rsi), %xmm4       /* A[i][k] */
    movsd   (%r11), %xmm5       /* B[k][j] */
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm0

    addq    $8, %rsi            /* pA += 8 */
    addq    -16(%rsp), %r11     /* pB += strideB */
    decq    %rax
    jmp     .L_s1_k_loop

.L_s1_store:
    /* tmp[i][j] = alpha * acc */
    mulsd   %xmm2, %xmm0        /* xmm0 = alpha * acc */
    lea     (%rdx, %rdx, 1), %rax  /* just to avoid dead code warning; actually we need address */
    /* Actually: address = rowTmp + j*8 */
    movq    %r12, %rax
    movq    %rax, %rax          /* placeholder */
    /* Compute: rowTmp was in rdx before j loop, but we overwrote rdx. 
       Let me recompute: */
    /* We saved rowTmp in... actually we didn't save it. Let me restructure. */
    
    /* Let me redo this section more carefully. */
    /* I'll use a different approach: save rowTmp in a register. */

    /* Actually, let me restart the whole thing with a cleaner structure. */
    /* I'll write a corrected version from scratch. */

    /* For now, jump to cleanup to avoid infinite loop during debugging */
    jmp     .L_done

.L_s1_next_i:
    incq    %rax
    jmp     .L_s1_i_loop

.L_s1_done:
    /* ================================================================ */
    /* STEP 2: D = alpha * (tmp * C) + beta * D                        */
    /* ================================================================ */
.L_done:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

/*
  I need to rewrite this properly. Let me do a clean implementation.
*/

    .globl mm2_impl
    .type   mm2_impl, @function

mm2_impl:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    /* Original stack args after 6 pushes (48 bytes) + 32 = 80 total adjustment */
    /* tmp = [rsp+88], A = [rsp+96], B = [rsp+104], C = [rsp+112], D = [rsp+120] */

    movq    %rdi, %r10          /* ni */
    movq    %rsi, %r8           /* nj */
    movq    %rdx, %r9           /* nk */
    movq    %rcx, %r11          /* nl */

    movq    88(%rsp), %r12      /* tmp */
    movq    96(%rsp), %r13      /* A */
    movq    104(%rsp), %r14     /* B */
    movq    112(%rsp), %r15     /* C */
    movq    120(%rsp), %rbx     /* D */

    movsd   %xmm0, %xmm2        /* alpha */
    movsd   %xmm1, %xmm3        /* beta */

    /* Strides */
    movq    %r9, %rax
    shlq    $3, %rax
    movq    %rax, -8(%rsp)      /* strideA */

    movq    %r8, %rax
    shlq    $3, %rax
    movq    %rax, -16(%rsp)     /* strideB */

    movq    %r11, %rax
    shlq    $3, %rax
    movq    %rax, -24(%rsp)     /* strideC */

    /* STEP 1: tmp = alpha * (A * B) */
    xorq    %rax, %rax
.L_s1_i:
    cmpq    %r10, %rax
    jge     .L_s1_end

    /* rowA = A + i*strideA */
    movq    %rax, %rcx
    imulq   -8(%rsp), %rcx
    lea     (%r13, %rcx), %rcx

    /* rowTmp = tmp + i*strideB */
    movq    %rax, %rdx
    imulq   -16(%rsp), %rdx
    lea     (%r12, %rdx), %rdx
    movq    %rdx, -32(%rsp)     /* save rowTmp */

    xorq    %rdx, %rdx          /* j = 0 */
.L_s1_j:
    cmpq    %r8, %rdx
    jge     .L_s1_next_i

    movq    %rcx, %rsi          /* pA = rowA */
    lea     (%r14, %rdx, 8), %r11  /* pB = B + j*8 */

    xorpd   %xmm0, %xmm0
    movq    %r9, %rax
.L_s1_k:
    testq   %rax, %rax
    jle     .L_s1_store

    movsd   (%rsi), %xmm4
    movsd   (%r11), %xmm5
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm0

    addq    $8, %rsi
    addq    -16(%rsp), %r11
    decq    %rax
    jmp     .L_s1_k

.L_s1_store:
    mulsd   %xmm2, %xmm0
    movq    -32(%rsp), %rax     /* rowTmp */
    lea     (%rax, %rdx, 8), %rax
    movsd   %xmm0, (%rax)

    incq    %rdx
    jmp     .L_s1_j

.L_s1_next_i:
    incq    %rax
    jmp     .L_s1_i

.L_s1_end:
    /* STEP 2: D = alpha * (tmp * C) + beta * D */
    xorq    %rax, %rax
.L_s2_i:
    cmpq    %r10, %rax
    jge     .L_end

    /* rowTmp = tmp + i*strideB */
    movq    %rax, %rcx
    imulq   -16(%rsp), %rcx
    lea     (%r12, %rcx), %rcx

    /* rowD = D + i*strideC */
    movq    %rax, %rdx
    imulq   -24(%rsp), %rdx
    lea     (%rbx, %rdx), %rdx
    movq    %rdx, -32(%rsp)     /* save rowD */

    xorq    %rdx, %rdx          /* l = 0 */
.L_s2_l:
    cmpq    %r11, %rdx
    jge     .L_s2_next_i

    /* old = D[i][l] */
    movq    -32(%rsp), %rax
    lea     (%rax, %rdx, 8), %rax
    movsd   (%rax), %xmm0

    /* acc = 0 */
    xorpd   %xmm1, %xmm1

    /* pTmp = rowTmp */
    movq    %rcx, %rsi

    /* pC = C + l*8 */
    lea     (%r15, %rdx, 8), %r11

    xorq    %rax, %rax          /* j = 0 */
.L_s2_j:
    cmpq    %r8, %rax
    jge     .L_s2_fin_l

    movsd   (%rsi), %xmm4       /* tmp[i][j] */
    movsd   (%r11), %xmm5       /* C[j][l] */
    mulsd   %xmm4, %xmm5
    addsd   %xmm5, %xmm1

    addq    $8, %rsi
    addq    -24(%rsp), %r11
    incq    %rax
    jmp     .L_s2_j

.L_s2_fin_l:
    /* D[i][l] = alpha*acc + beta*old */
    mulsd   %xmm2, %xmm1
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, %xmm1

    movq    -32(%rsp), %rax
    lea     (%rax, %rdx, 8), %rax
    movsd   %xmm1, (%rax)

    incq    %rdx
    jmp     .L_s2_l

.L_s2_next_i:
    incq    %rax
    jmp     .L_s2_i

.L_end:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2_impl, .-mm2_impl

/* Alias mm2 to mm2_impl */
    .set mm2, mm2_impl
    .type mm2, @function
