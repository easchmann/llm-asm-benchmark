/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Computes: D = alpha * A * B * C + beta * D
 *           tmp (ni x nj) receives alpha * A * B as the intermediate result.
 *
 * A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj, row-major.
 *
 * GNU assembler, AT&T syntax, System V AMD64 calling convention.
 * Uses AVX/AVX2 (no AVX-512, no FMA3, no function calls).
 *
 * Argument mapping (SysV):
 *   ni  -> rdi, nj -> rsi, nk -> rdx, nl -> rcx
 *   alpha -> xmm0, beta -> xmm1
 *   tmp -> r8, A -> r9, B -> [rsp+8], C -> [rsp+16], D -> [rsp+24] (at entry)
 */

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq  %rdi, %r12            /* r12 = ni (constant) */
    movq  %rsi, %r13            /* r13 = nj (constant) */
    movq  %rdx, %r15            /* r15 = nk (constant) */
    movq  %rcx, %r14            /* r14 = nl (constant) */

    vbroadcastsd %xmm0, %ymm15  /* ymm15 = alpha (broadcast) */
    vbroadcastsd %xmm1, %ymm14  /* ymm14 = beta  (broadcast) */

    /* ------------------------------------------------------------------ */
    /* Zero tmp (ni*nj doubles)                                            */
    /* ------------------------------------------------------------------ */
    movq  %r12, %rax
    imulq %r13, %rax            /* rax = ni*nj */
    movq  %r8,  %rbx            /* rbx = tmp */
    vxorpd %ymm0, %ymm0, %ymm0
.Lzero4:
    cmpq  $4, %rax
    jb    .Lzero_tail
    vmovupd %ymm0, (%rbx)
    addq  $32, %rbx
    subq  $4, %rax
    jmp   .Lzero4
.Lzero_tail:
    testq %rax, %rax
    jz    .Lzero_done
    vmovsd %xmm0, (%rbx)
    addq  $8, %rbx
    decq  %rax
    jmp   .Lzero_tail
.Lzero_done:

    /* ------------------------------------------------------------------ */
    /* Phase 1: tmp = alpha * A * B                                        */
    /*   r8  = tmp base, r9 = A base, rbp = B base                         */
    /*   r10 = A row ptr, rbx = tmp row ptr, r11 = k, rdx = i              */
    /*   rdi = nj4, rsi = j, rcx = B row ptr                               */
    /* ------------------------------------------------------------------ */
    movq  56(%rsp), %rbp        /* B (ret addr at 48 after 6 pushes) */
    movq  %r9,  %r10            /* Arow = A */
    movq  %r8,  %rbx            /* tmprow = tmp */
    movq  %r12, %rdx            /* i = ni */
    movq  %r13, %rdi
    andq  $-4, %rdi             /* rdi = nj & ~3 */

.Ls1_i:
    xorl  %r11d, %r11d          /* k = 0 */
.Ls1_k:
    cmpq  %r15, %r11
    jae   .Ls1_row
    vbroadcastsd (%r10,%r11,8), %ymm1   /* A[i][k] */
    vmulpd %ymm15, %ymm1, %ymm1         /* alpha * A[i][k] */
    leaq  (%rbp,%r11,8), %rcx           /* &B[k][0] */
    xorl  %esi, %esi            /* j = 0 */
.Ls1_j:
    cmpq  %rdi, %rsi
    jae   .Ls1_j_tail
    vmovupd (%rcx,%rsi,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%rbx,%rsi,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rbx,%rsi,8)
    addq  $4, %rsi
    jmp   .Ls1_j
.Ls1_j_tail:
    cmpq  %r13, %rsi
    jae   .Ls1_k_next
    vmovsd (%rcx,%rsi,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%rbx,%rsi,8), %xmm2, %xmm2
    vmovsd %xmm2, (%rbx,%rsi,8)
    incq  %rsi
    jmp   .Ls1_j_tail
.Ls1_k_next:
    incq  %r11
    jmp   .Ls1_k
.Ls1_row:
    movq  %r15, %rax
    shlq  $3, %rax
    addq  %rax, %r10            /* Arow += nk */
    movq  %r13, %rax
    shlq  $3, %rax
    addq  %rax, %rbx            /* tmprow += nj */
    decq  %rdx
    jnz   .Ls1_i

    /* ------------------------------------------------------------------ */
    /* Phase 2: D = beta * D + tmp * C                                     */
    /*   r8 = tmp base, rcx = C base, rsi = D base (then reused)           */
    /*   r10 = D row ptr, rbx = tmp row ptr, r11 = j, rdx = C row ptr      */
    /*   rdi = nl4, rsi = l, r15 = i                                       */
    /* ------------------------------------------------------------------ */
    movq  %r12, %r15            /* i = ni */
    movq  64(%rsp), %rcx        /* C */
    movq  72(%rsp), %rsi        /* D */
    movq  %rsi, %r10            /* Drow = D */
    movq  %r8,  %rbx            /* tmprow = tmp */
    movq  %r14, %rdi
    andq  $-4, %rdi             /* rdi = nl & ~3 */

.Ls2_i:
    /* Drow *= beta */
    xorl  %esi, %esi
.Ls2_beta:
    cmpq  %rdi, %rsi
    jae   .Ls2_beta_tail
    vmovupd (%r10,%rsi,8), %ymm2
    vmulpd %ymm14, %ymm2, %ymm2
    vmovupd %ymm2, (%r10,%rsi,8)
    addq  $4, %rsi
    jmp   .Ls2_beta
.Ls2_beta_tail:
    cmpq  %r14, %rsi
    jae   .Ls2_j
    vmovsd (%r10,%rsi,8), %xmm2
    vmulsd %xmm14, %xmm2, %xmm2
    vmovsd %xmm2, (%r10,%rsi,8)
    incq  %rsi
    jmp   .Ls2_beta_tail

.Ls2_j:
    xorl  %r11d, %r11d          /* j = 0 */
.Ls2_j_loop:
    cmpq  %r13, %r11
    jae   .Ls2_i_next
    vbroadcastsd (%rbx,%r11,8), %ymm1   /* tmp[i][j] */
    movq  %r11, %rax
    imulq %r14, %rax
    leaq  (%rcx,%rax,8), %rdx           /* &C[j][0] */
    xorl  %esi, %esi            /* l = 0 */
.Ls2_l:
    cmpq  %rdi, %rsi
    jae   .Ls2_l_tail
    vmovupd (%rdx,%rsi,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd (%r10,%rsi,8), %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r10,%rsi,8)
    addq  $4, %rsi
    jmp   .Ls2_l
.Ls2_l_tail:
    cmpq  %r14, %rsi
    jae   .Ls2_j_next
    vmovsd (%rdx,%rsi,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd (%r10,%rsi,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r10,%rsi,8)
    incq  %rsi
    jmp   .Ls2_l_tail
.Ls2_j_next:
    incq  %r11
    jmp   .Ls2_j_loop
.Ls2_i_next:
    movq  %r13, %rax
    shlq  $3, %rax
    addq  %rax, %rbx            /* tmprow += nj */
    movq  %r14, %rax
    shlq  $3, %rax
    addq  %rax, %r10            /* Drow += nl */
    decq  %r15
    jnz   .Ls2_i

    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size mm2, .-mm2
