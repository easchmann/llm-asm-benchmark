    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10      /* B */
    movq    64(%rsp), %r11      /* C */
    movq    72(%rsp), %r12      /* D */

    vxorpd  %ymm6, %ymm6, %ymm6 /* persistent zero vector */

    /* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
    movq    %r9, %r14           /* r14 = row pointer into A (A base saved) */
    movq    %rsi, %r9
    andq    $-4, %r9            /* r9 = nj & -4 */

    xorq    %rbx, %rbx          /* i = 0 */
    movq    %r8, %r13           /* r13 = row pointer into tmp */
.Lp1_i:
    cmpq    %rdi, %rbx
    jae     .Lp1_done

    /* zero tmp[i][0..nj) */
    xorq    %rax, %rax          /* j = 0 */
.Lp1_zero_vec:
    cmpq    %r9, %rax
    jae     .Lp1_zero_scalar
    vmovupd %ymm6, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_zero_vec
.Lp1_zero_scalar:
    cmpq    %rsi, %rax
    jae     .Lp1_zero_done
    vmovsd  %xmm6, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_zero_scalar
.Lp1_zero_done:

    xorq    %rbp, %rbp          /* k = 0 */
    movq    %r10, %r15          /* r15 = row pointer into B */
.Lp1_k:
    cmpq    %rdx, %rbp
    jae     .Lp1_k_done
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2 /* s = alpha * A[i][k] */
    vbroadcastsd %xmm2, %ymm2
    xorq    %rax, %rax          /* j = 0 */
.Lp1_j_vec:
    cmpq    %r9, %rax
    jae     .Lp1_j_scalar
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lp1_j_vec
.Lp1_j_scalar:
    cmpq    %rsi, %rax
    jae     .Lp1_j_done
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5 /* xmm2 low lane still holds s */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lp1_j_scalar
.Lp1_j_done:
    leaq    (%r15,%rsi,8), %r15 /* next row of B (stride 8*nj) */
    incq    %rbp
    jmp     .Lp1_k
.Lp1_k_done:

    leaq    (%r13,%rsi,8), %r13 /* next row of tmp */
    leaq    (%r14,%rdx,8), %r14 /* next row of A (stride 8*nk) */
    incq    %rbx
    jmp     .Lp1_i
.Lp1_done:

    /* ---------------- Phase 2: D = beta * D + tmp * C ---------------- */
    movq    %rcx, %r9
    andq    $-4, %r9            /* r9 = nl & -4 */
    vbroadcastsd %xmm1, %ymm3   /* broadcast beta */

    xorq    %rbx, %rbx          /* i = 0 */
    movq    %r8, %r13           /* r13 = row pointer into tmp */
    movq    %r12, %r14          /* r14 = row pointer into D */
.Lp2_i:
    cmpq    %rdi, %rbx
    jae     .Lp2_done

    /* D[i][0..nl) *= beta */
    xorq    %rax, %rax          /* l = 0 */
.Lp2_scale_vec:
    cmpq    %r9, %rax
    jae     .Lp2_scale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_scale_vec
.Lp2_scale_scalar:
    cmpq    %rcx, %rax
    jae     .Lp2_scale_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_scale_scalar
.Lp2_scale_done:

    xorq    %rbp, %rbp          /* j = 0 */
    movq    %r11, %r15          /* r15 = row pointer into C */
.Lp2_j:
    cmpq    %rsi, %rbp
    jae     .Lp2_j_done
    vbroadcastsd (%r13,%rbp,8), %ymm2 /* tmp[i][j] */
    xorq    %rax, %rax          /* l = 0 */
.Lp2_l_vec:
    cmpq    %r9, %rax
    jae     .Lp2_l_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd  %ymm5, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Lp2_l_vec
.Lp2_l_scalar:
    cmpq    %rcx, %rax
    jae     .Lp2_l_done
    vmovsd  (%r14,%rax,8), %xmm4
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    incq    %rax
    jmp     .Lp2_l_scalar
.Lp2_l_done:
    leaq    (%r15,%rcx,8), %r15 /* next row of C (stride 8*nl) */
    incq    %rbp
    jmp     .Lp2_j
.Lp2_j_done:

    leaq    (%r13,%rsi,8), %r13 /* next row of tmp */
    leaq    (%r14,%rcx,8), %r14 /* next row of D (stride 8*nl) */
    incq    %rbx
    jmp     .Lp2_i
.Lp2_done:

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm2, .-mm2
