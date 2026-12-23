    .text
    .globl mm2
    .type mm2, @function
mm2:
    /* void mm2(long ni, long nj, long nk, long nl,
     *          double alpha, double beta,
     *          double *tmp, const double *A, const double *B,
     *          const double *C, double *D)
     *
     *    rdi = ni, rsi = nj, rdx = nk, rcx = nl
     *   xmm0 = alpha, xmm1 = beta
     *    stack(0)  -> tmp
     *    stack(8)  -> A
     *    stack(16) -> B
     *    stack(24) -> C
     *    stack(32) -> D
     */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          /* alignment (6 pushes = 48 bytes, +8 = 56, not 16 aligned... wait) */

/* 
 * Standard SysV: pushes + subq must result in a 16-byte aligned stack before call (rsp % 16 == 0).
 * 6 pushes = 48 bytes. 48 % 16 = 8. 
 * To correct alignment (make it 16), we must subtract 8 bytes more from RSP.
 * So `subq $8, %rsp` is correct for alignment.
 * Stack arguments are at offsets relative to RSP:
 * Offsets:
 *   0(%rsp) = Alignment padding
 *   8(%rsp) = tmp
 *   16(%rsp) = A
 *   24(%rsp) = B
 *   32(%rsp) = C
 *   40(%rsp) = D
 */

    movq    8(%rsp), %r8      /* r8 = tmp */
    movq    16(%rsp), %r9     /* r9 = A */
    movq    24(%rsp), %r14    /* r14 = B */
    movq    32(%rsp), %r15    /* r15 = C */
    movq    40(%rsp), %rbx    /* rbx = D */
    movq    %rdi, %r10        /* r10 = ni */
    movq    %rsi, %r11        /* r11 = nj */
    movq    %rdx, %r12        /* r12 = nk */
    movq    %rcx, %r13        /* r13 = nl */

    vbroadcastsd %xmm0, %ymm13   /* alpha x 4 */
    vbroadcastsd %xmm1, %ymm14   /* beta  x 4 */

    /* Stage 1: tmp = alpha * A * B */
    xorq    %rax, %rax
.L1_i:
    cmpq    %r10, %rax
    jge     .L2_start

    /* rdi = &A[i*nk], rsi = &tmp[i*nj] */
    movq    %rax, %rdx
    imulq   %r12, %rdx
    leaq    (%r9,%rdx,8), %rdi

    movq    %rax, %rdx
    imulq   %r11, %rdx
    leaq    (%r8,%rdx,8), %rsi

    xorq    %rdx, %rdx
.L1_j:
    cmpq    %r11, %rdx
    jge     .L1_i_next

    movq    %r11, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L1_tail

    /* Vectorized j_block */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbp, %rbp
.L1_k:
    cmpq    %r12, %rbp
    jge     .L1_k_done

    movq    %rbp, %rcx
    imulq   %r11, %rcx
    leaq    (%r14,%rcx,8), %rcx      /* &B[k*nj] */

    vbroadcastsd (%rdi,%rbp,8), %ymm2 /* A[i,k] */
    vmovupd (%rcx,%rdx,8), %ymm3      /* B[k,j..j+3] */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rbp
    jmp     .L1_k
.L1_k_done:
    /* Multiply by alpha */
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rdx,8)
    addq    $4, %rdx
    jmp     .L1_j

.L1_tail:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rbp, %rbp
.L1_tail_k:
    cmpq    %r12, %rbp
    jge     .L1_tail_k_done

    movq    %rbp, %rcx
    imulq   %r11, %rcx
    leaq    (%r14,%rcx,8), %rcx

    vmovsd  (%rdi,%rbp,8), %xmm2
    vmulsd  (%rcx,%rdx,8), %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm0

    incq    %rbp
    jmp     .L1_tail_k
.L1_tail_k_done:
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rdx,8)
    incq    %rdx
    jmp     .L1_j

.L1_i_next:
    incq    %rax
    jmp     .L1_i

    /* Stage 2: D = tmp * C + beta * D */
.L2_start:
    xorq    %rax, %rax
.L2_i:
    cmpq    %r10, %rax
    jge     .L_done

    /* rsi = &tmp[i*nj], rdi = &D[i*nl] */
    movq    %rax, %rdx
    imulq   %r11, %rdx
    leaq    (%r8,%rdx,8), %rsi

    movq    %rax, %rdx
    imulq   %r13, %rdx
    leaq    (%rbx,%rdx,8), %rdi

    xorq    %rdx, %rdx
.L2_l:
    cmpq    %r13, %rdx
    jge     .L2_i_next

    movq    %r13, %rcx
    subq    %rdx, %rcx
    cmpq    $4, %rcx
    jl      .L2_tail

    /* Vectorized l_block */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rbp, %rbp
.L2_j:
    cmpq    %r11, %rbp
    jge     .L2_j_done

    movq    %rbp, %rcx
    imulq   %r13, %rcx
    leaq    (%r15,%rcx,8), %rcx      /* &C[j*nl] */

    vbroadcastsd (%rsi,%rbp,8), %ymm2 /* tmp[i,j] */
    vmovupd (%rcx,%rdx,8), %ymm3      /* C[j,l..l+3] */
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    incq    %rbp
    jmp     .L2_j
.L2_j_done:
    /* Multiply existing D by beta and add product */
    vmovupd (%rdi,%rdx,8), %ymm1
    vmulpd  %ymm14, %ymm1, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdi,%rdx,8)

    addq    $4, %rdx
    jmp     .L2_l

.L2_tail:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %rbp, %rbp
.L2_tail_j:
    cmpq    %r11, %rbp
    jge     .L2_tail_j_done

    movq    %rbp, %rcx
    imulq   %r13, %rcx
    leaq    (%r15,%rcx,8), %rcx

    vmovsd  (%rsi,%rbp,8), %xmm2
    vmulsd  (%rcx,%rdx,8), %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm0

    incq    %rbp
    jmp     .L2_tail_j
.L2_tail_j_done:
    vmovsd  (%rdi,%rdx,8), %xmm1
    vmulsd  %xmm14, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm0
    vmovsd  %xmm0, (%rdi,%rdx,8)

    incq    %rdx
    jmp     .L2_l

.L2_i_next:
    incq    %rax
    jmp     .L2_i

.L_done:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
