/* void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B) */
.section .text
.balign 32
.globl gemm
.type gemm,@function

gemm:
    /* ------------------------------------------------------------
     *  System V AMD64 ABI register mapping:
     *  rdi = ni, rsi = nj, rdx = nk
     *  xmm0 = alpha, xmm1 = beta
     *  rdi = C  (5th arg, after shadow space if any, but Linux passes
     *             first 6 integer/pointer args in registers)
     *  Actually Linux x86-64: first 6 integer/pointer args in RDI,RSI,RDX,RCX,R8,R9
     *  First 8 FP args in XMM0..XMM7.
     *  So: ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1, C=rcx, A=r8, B=r9
     * ----------------------------------------------------------*/
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp                 /* 16-byte align + spill space */

    movq    %rdi, %r13                /* ni */
    movq    %rsi, %r14                /* nj */
    movq    %rdx, %r15                /* nk */
    movq    %rcx, %r10                /* C */
    movq    %r8,  %r11                /* A */
    movq    %r9,  %r12                /* B */

    vmovsd  %xmm0, %xmm5              /* alpha */
    vmovsd  %xmm1, %xmm6              /* beta  */
    vbroadcastsd %xmm5, %ymm5         /* ymm5 = alpha */
    vbroadcastsd %xmm6, %ymm6         /* ymm6 = beta  */

    xorq    %rax, %rax                /* i = 0 */
.L_outer_i:
    cmpq    %r13, %rax
    jge     .L_done_i

    xorq    %rbx, %rbx                /* j = 0 */
.L_outer_j:
    cmpq    %r14, %rbx
    jge     .L_done_j

    /* ------------------------------------------------------------
     *  Compute C[i,j] = beta*C[i,j] + alpha * sum_k A[i,k]*B[k,j]
     *  We process k in chunks of 4 (AVX2 ymm = 4 doubles).
     * ----------------------------------------------------------*/
    vxorpd  %ymm0, %ymm0, %ymm0       /* accumulator = 0 */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* A row pointer: A + i * nk */
    leaq    (%r11,%rax,8), %r8
    imulq   %r15, %r8                 /* r8 = A + i*nk*8 */

    /* B column base pointer: B + j*8 (stride = nj*8) */
    leaq    (%r12,%rbx,8), %r9        /* r9 = B + j*8 */

    xorq    %rcx, %rcx                /* k = 0 */
.L_inner_k4:
    leaq    (%rcx,%r15), %rdx
    subq    $4, %rdx
    cmpq    %rcx, %rdx
    jl      .L_inner_k_rem

    /* Load 4 elements of A[i, k:k+3] (contiguous) */
    vmovupd (%r8,%rcx,8), %ymm4       /* ymm4 = A[i,k..k+3] */
    /* Broadcast each to separate ymm for FMA with B column */
    vbroadcastsd (%r8,%rcx,8),     %ymm7
    vbroadcastsd 8(%r8,%rcx,8),    %ymm8
    vbroadcastsd 16(%r8,%rcx,8),   %ymm9
    vbroadcastsd 24(%r8,%rcx,8),   %ymm10

    /* Load 4 elements of B[k:k+3, j] (strided by nj) */
    vmovsd  (%r9,%rcx,8), %xmm11
    vmovsd  (%r9,%rcx,8), %xmm12
    vmovsd  (%r9,%rcx,8), %xmm13
    vmovsd  (%r9,%rcx,8), %xmm14
    /* This is wrong - need strided loads. Let's fix: */
    /* B[k, j] is at B + k*nj*8 + j*8 = r9 + k*nj*8 */
    /* We'll compute stride = nj*8 in a register */

    /* Actually, let's restructure the inner loop properly */
    jmp .L_restart_inner

.L_restart_inner:
    /* Precompute B stride = nj * 8 */
    leaq    (%r14,%r14,4), %rdx       /* nj * 5 */
    leaq    (%rdx,%rdx,2), %rdx       /* nj * 10 */
    shlq    $3, %rdx                  /* nj * 80? No. Let's just use imul */
    /* Simpler: imul $8, %r14, %rdx */
    imulq   $8, %r14, %rdx            /* rdx = nj*8 (B row stride in bytes) */

    xorq    %rcx, %rcx                /* k = 0 */
.L_inner_k4_fixed:
    cmpq    %r15, %rcx
    jge     .L_k_done
    leaq    4(%rcx), %rsi
    cmpq    %r15, %rsi
    jg      .L_inner_k_rem_fixed

    /* Load A[i, k:k+3] */
    vmovupd (%r8,%rcx,8), %ymm4
    vbroadcastsd (%r8,%rcx,8),     %ymm7
    vbroadcastsd 8(%r8,%rcx,8),    %ymm8
    vbroadcastsd 16(%r8,%rcx,8),   %ymm9
    vbroadcastsd 24(%r8,%rcx,8),   %ymm10

    /* Load B[k:k+3, j] - strided by rdx */
    vmovsd  (%r9,%rcx,8), %xmm11    /* k*8? No: B + k*nj*8 + j*8 = r9 + k*rdx */
    /* r9 = B + j*8. So B[k,j] = r9 + k*rdx */
    vmovsd  (%r9,%rcx,8), %xmm11    /* Wrong indexing. Need k*rdx */
    /* Use rsi as k index, but we need byte offset k*rdx */
    /* Let's use rsi = k, and compute offset = rsi*rdx */
    /* Better: keep k in rcx, use lea for address */
    /* Address = r9 + rcx*rdx? No scale for rdx. Use rsi as temp */
    movq    %rcx, %rsi
    imulq   %rdx, %rsi              /* rsi = k * nj*8 */
    vmovsd  (%r9,%rsi), %xmm11
    leaq    1(%rcx), %rsi
    imulq   %rdx, %rsi
    vmovsd  (%r9,%rsi), %xmm12
    leaq    2(%rcx), %rsi
    imulq   %rdx, %rsi
    vmovsd  (%r9,%rsi), %xmm13
    leaq    3(%rcx), %rsi
    imulq   %rdx, %rsi
    vmovsd  (%r9,%rsi), %xmm14

    /* Build ymm registers for B column elements */
    vinsertf128 $1, %xmm11, %ymm11, %ymm11
    vinsertf128 $1, %xmm12, %ymm12, %ymm12
    vinsertf128 $1, %xmm13, %ymm13, %ymm13
    vinsertf128 $1, %xmm14, %ymm14, %ymm14

    /* Accumulate */
    vfmadd231pd %ymm7,  %ymm11, %ymm0
    vfmadd231pd %ymm8,  %ymm12, %ymm1
    vfmadd231pd %ymm9,  %ymm13, %ymm2
    vfmadd231pd %ymm10, %ymm14, %ymm3

    addq    $4, %rcx
    jmp     .L_inner_k4_fixed

.L_inner_k_rem_fixed:
    cmpq    %r15, %rcx
    jge     .L_k_done

    /* Remainder loop (scalar) */
    vmovsd  (%r8,%rcx,8), %xmm4
    movq    %rcx, %rsi
    imulq   %rdx, %rsi
    vmovsd  (%r9,%rsi), %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm0, %xmm0       /* only low lane of ymm0 used */
    addq    $1, %rcx
    jmp     .L_inner_k_rem_fixed

.L_k_done:
    /* Horizontal add of ymm0..ymm3 */
    vhaddpd %ymm1, %ymm0, %ymm0
    vhaddpd %ymm3, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0       /* sum in xmm0 low */

    /* C[i,j] = beta*C[i,j] + alpha*sum */
    /* C + i*nj*8 + j*8 */
    leaq    (%r10,%rax,8), %r8
    imulq   %r14, %r8
    addq    %rbx, %r8
    vmovsd  (%r8), %xmm1              /* load C[i,j]  */
    vmulsd  %xmm6, %xmm1, %xmm1       /* beta * C */
    vmulsd  %xmm5, %xmm0, %xmm0       /* alpha * sum */
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8)              /* store */

    addq    $1, %rbx
    jmp     .L_outer_j

.L_done_j:
    addq    $1, %rax
    jmp     .L_outer_i

.L_done_i:
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
