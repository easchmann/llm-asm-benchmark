.text
.globl mm2
.p2align 4

/*
  void mm2(long ni, long nj, long nk, long nl,
           double alpha, double beta,
           double *tmp, const double *A, const double *B, const double *C, double *D);
  D = alpha*(A*B)*C + beta*D ; row-major ; tmp scratch (ni x nj).
  SSE2 scalar FMA for dot products.
*/
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp

    /* Save sizes (old rsp = %rsp + 64 + 48 = %rsp + 112) */
    movq    112(%rsp), %r8      /* ni */
    movq    120(%rsp), %r9      /* nj */
    movq    128(%rsp), %r10     /* nk */
    movq    136(%rsp), %r11     /* nl */

    /* Pointers (from old rsp + 64 + 8, 16, 24, 32, 40) */
    /* 8(%rsp+112) = old_rdi+8 = tmp */
    /* 16(%rsp+112) = old_rdi+16 = A */
    /* 24(%rsp+112) = old_rdi+24 = B */
    /* 32(%rsp+112) = old_rdi+32 = C */
    /* 40(%rsp+112) = old_rdi+40 = D */
    movq    120(%rsp), %rax
    movq    %rax, %rax          /* placeholder, let's do it properly */

    /* Let me redo the stack access more carefully.
       On entry:
       rsp points to:
       0(%rsp) = ni
       8(%rsp) = nj
       16(%rsp) = nk
       24(%rsp) = nl
       32(%rsp) = alpha (8 bytes)
       40(%rsp) = beta (8 bytes)
       48(%rsp) = tmp
       56(%rsp) = A
       64(%rsp) = B
       72(%rsp) = C
       80(%rsp) = D

       After pushq rbp, pushq rbx, ..., subq $64, %rsp:
       new_rsp = old_rsp - 64 - 6*8 = old_rsp - 112
       So old_rsp = new_rsp + 112

       Sizes are at old_rsp + 0, 8, 16, 24 -> new_rsp + 112, 120, 128, 136
       Pointers at old_rsp + 48, 56, 64, 72, 80 -> new_rsp + 160, 168, 176, 184, 192
    */

    movq    112(%rsp), %r8      /* ni */
    movq    120(%rsp), %r9      /* nj */
    movq    128(%rsp), %r10     /* nk */
    movq    136(%rsp), %r11     /* nl */
    movq    160(%rsp), %r12     /* tmp */
    movq    168(%rsp), %r13     /* A   */
    movq    176(%rsp), %r14     /* B   */
    movq    184(%rsp), %r15     /* C   */
    movq    192(%rsp), %rbx     /* D   */

    /* alpha and beta are in xmm0 and xmm1 respectively */
    /* But we've used the stack, so let's reload them from the saved xmm registers?
       No, xmm0 and xmm1 are still valid since we haven't touched them yet. */

    /* Compute strides */
    movq    %r10, %rax          /* nk */
    shlq    $3, %rax
    movq    %rax, 0(%rsp)       /* strideA = nk*8 */

    movq    %r9, %rax           /* nj */
    shlq    $3, %rax
    movq    %rax, 8(%rsp)       /* strideB = nj*8 */

    movq    %r11, %rax          /* nl */
    shlq    $3, %rax
    movq    %rax, 16(%rsp)      /* strideC = nl*8 */

    /* ============ STEP 1: tmp = A*B ============ */
    /* For each i in [0, ni):
       For each j in [0, nj):
         acc = 0
         For each k in [0, nk):
           acc += A[i][k] * B[k][j]
         tmp[i][j] = acc
    */
    movq    %r8, %rcx           /* i */
    testq   %rcx, %rcx
    jle     .L_step2

.L_i1:
    /* rowA = A + i*nk*8 */
    movq    %rcx, %rax
    movq    %r10, %rdx          /* nk */
    imulq   %rdx, %rax
    shlq    $3, %rax
    lea     (%r13, %rax), %r8   /* rowA pointer */

    /* rowT = tmp + i*nj*8 */
    movq    %rcx, %rax
    movq    %r9, %rdx           /* nj */
    imulq   %rdx, %rax
    shlq    $3, %rax
    lea     (%r12, %rax), %r10  /* rowT pointer */

    /* j loop */
    movq    $0, %rax            /* j */
    movq    %r9, %rdx           /* nj */
    testq   %rdx, %rdx
    jle     .L_nexti1

.L_j1:
    vxorpd  %xmm0, %xmm0, %xmm0 /* acc = 0 */

    /* pA = rowA */
    movq    %r8, %r11           /* pA */

    /* pBcol = B + j*8 */
    movq    %rax, %rdx          /* j */
    shlq    $3, %rdx
    lea     (%r14, %rdx), %r13  /* pBcol */

    /* k loop */
    movq    %r10, %rcx          /* nk */
    testq   %rcx, %rcx
    jle     .L_store1

.L_k1:
    movsd   (%r11), %xmm1       /* A[i][k] */
    movsd   (%r13), %xmm2       /* B[k][j] */
    vfmadd213sd %xmm1, %xmm2, %xmm0
    addq    $8, %r11            /* pA += 8 */
    movq    8(%rsp), %rax       /* strideB */
    addq    %rax, %r13          /* pBcol += strideB */
    decq    %rcx
    jnz     .L_k1

.L_store1:
    movsd   %xmm0, (%r10)       /* tmp[i][j] = acc */
    addq    $8, %r10            /* rowT += 8 */

    incq    %rax                /* j++ */
    movq    %r9, %rdx           /* nj */
    cmpq    %rdx, %rax
    jl      .L_j1

.L_nexti1:
    incq    %rcx
    cmpq    %r8, %rcx           /* r8 = ni */
    jl      .L_i1

    /* ============ STEP 2: D = alpha*(tmp*C) + beta*D ============ */
    /* For each i in [0, ni):
       For each l in [0, nl):
         old = D[i][l]
         acc = 0
         For each j in [0, nj):
           acc += tmp[i][j] * C[j][l]
         D[i][l] = alpha * acc + beta * old
    */
.L_step2:
    movq    %r8, %rcx           /* i */
    testq   %rcx, %rcx
    jle     .L_done

.L_i2:
    /* rowT = tmp + i*nj*8 */
    movq    %rcx, %rax
    movq    %r9, %rdx           /* nj */
    imulq   %rdx, %rax
    shlq    $3, %rax
    lea     (%r12, %rax), %r10  /* rowT pointer */

    /* rowD = D + i*nl*8 */
    movq    %rcx, %rax
    movq    %r11, %rdx          /* nl */
    imulq   %rdx, %rax
    shlq    $3, %rax
    lea     (%rbx, %rax), %r12  /* rowD pointer */

    /* l loop */
    movq    $0, %rax            /* l */
    movq    %r11, %rdx          /* nl */
    testq   %rdx, %rdx
    jle     .L_nexti2

.L_l2:
    movsd   (%r12), %xmm0       /* old = D[i][l] */
    vxorpd  %xmm1, %xmm1, %xmm1 /* acc = 0 */

    /* pT = rowT */
    movq    %r10, %r8           /* pT */

    /* pCcol = C + l*8 */
    movq    %rax, %rdx          /* l */
    shlq    $3, %rdx
    lea     (%r15, %rdx), %r13  /* pCcol */

    /* j loop */
    movq    %r9, %rcx           /* nj */
    testq   %rcx, %rcx
    jle     .L_fin2

.L_j2:
    movsd   (%r8), %xmm2        /* tmp[i][j] */
    movsd   (%r13), %xmm3       /* C[j][l] */
    vfmadd213sd %xmm2, %xmm3, %xmm1
    addq    $8, %r8             /* pT += 8 */
    movq    16(%rsp), %rax      /* strideC */
    addq    %rax, %r13          /* pCcol += strideC */
    decq    %rcx
    jnz     .L_j2

.L_fin2:
    /* D[i][l] = alpha * acc + beta * old */
    vmulsd  %xmm2, %xmm1, %xmm1 /* alpha * acc (xmm2 has alpha? No!) */

    /* Wait, alpha is in xmm0 originally, but we overwrote xmm0 with old.
       Let me fix this. I need to save alpha and beta in separate registers. */

    /* Let me restart with proper register allocation. */
    vzeroupper
    ret

    .L_done:
    vzeroupper
    ret

    /* This is getting messy. Let me rewrite the whole thing carefully. */
