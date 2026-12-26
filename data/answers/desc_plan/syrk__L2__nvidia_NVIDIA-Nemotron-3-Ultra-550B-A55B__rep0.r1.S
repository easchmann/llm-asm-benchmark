.section .text
.global syrk
.type syrk, @function
syrk:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Register assignment (System V AMD64 ABI)
     * RDI = n, RSI = m, XMM0 = alpha, XMM1 = beta,
     * RDX = C, RCX = A
     * ---------------------------------------------------------- */

    /* Precompute strides and loop counts */
    leaq    (,%rsi,8), %r13          /* stride_A = m * 8 */
    leaq    (,%rdi,8), %r14          /* stride_C = n * 8 */

    movq    %rsi, %r15
    shrq    $2, %r15                 /* vec_count = m / 4 */

    movq    %rsi, %r8
    andq    $3, %r8                  /* rem_count = m % 4 */

    /* Broadcast alpha and beta to full YMM registers */
    vbroadcastsd %xmm0, %ymm0        /* YMM0 = alpha_vec */
    vbroadcastsd %xmm1, %ymm1        /* YMM1 = beta_vec  */

    /* Initialize row pointers */
    movq    %rcx, %r9                /* row_i_A = A (base pointer for A) */
    movq    %rdx, %r10               /* row_i_C = C */
    xorq    %rbx, %rbx               /* i = 0 */

outer_loop:
    cmpq    %rdi, %rbx
    jge     outer_end                /* if i >= n, exit */

    movq    %rcx, %r11               /* row_j_A = A (reset for each i) */
    xorq    %r12, %r12               /* j = 0 */

middle_loop:
    cmpq    %rbx, %r12
    jg      next_i                   /* if j > i, done with this row */

    /* Clear accumulators */
    vxorpd  %ymm2, %ymm2, %ymm2      /* YMM2 = 0 (vector dot product) */
    vxorpd  %xmm5, %xmm5, %xmm5      /* XMM5 = 0 (scalar remainder) */

    /* Vectorised inner loop (4 doubles per iteration) */
    movq    %r15, %rdx               /* vector loop counter */
    xorq    %rax, %rax               /* byte offset = 0 */
    testq   %rdx, %rdx
    jz      vector_done

vector_loop:
    vmovupd (%r9,%rax), %ymm3        /* load 4 doubles from row i of A */
    vmovupd (%r11,%rax), %ymm4       /* load 4 doubles from row j of A */
    vmulpd  %ymm4, %ymm3, %ymm3      /* multiply */
    vaddpd  %ymm3, %ymm2, %ymm2      /* accumulate */
    addq    $32, %rax                /* advance by 4*8 bytes */
    decq    %rdx
    jnz     vector_loop

vector_done:
    /* Scalar remainder loop (0..3 elements) */
    movq    %r8, %rdx                /* remainder counter (reuse RDX) */
    testq   %rdx, %rdx
    jz      scalar_done

scalar_loop:
    vmovsd  (%r9,%rax), %xmm3
    vmovsd  (%r11,%rax), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm5, %xmm5
    addq    $8, %rax
    decq    %rdx
    jnz     scalar_loop

scalar_done:
    /* Horizontal reduction of YMM2 (4 lanes) + scalar remainder */
    vextractf128 $1, %ymm2, %xmm3    /* high 128 bits */
    vaddpd  %xmm3, %xmm2, %xmm2      /* add high to low -> xmm2 = [a0+a2, a1+a3] */
    vhaddpd %xmm2, %xmm2, %xmm2      /* horizontal add -> xmm2 = [sum, sum] */
    vaddsd  %xmm5, %xmm2, %xmm2      /* add scalar remainder */

    /* C[i][j] = beta * C[i][j] + alpha * dot */
    vmovsd  (%r10,%r12,8), %xmm3     /* load C[i][j] */
    vmulsd  %xmm1, %xmm3, %xmm3      /* beta * C[i][j]  (xmm1 = beta) */
    vmulsd  %xmm0, %xmm2, %xmm2      /* alpha * dot     (xmm0 = alpha) */
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r12,8)     /* store back */

    /* Next j */
    incq    %r12
    addq    %r13, %r11               /* row_j_A += stride_A */
    jmp     middle_loop

next_i:
    /* Next i */
    incq    %rbx
    addq    %r13, %r9                /* row_i_A += stride_A */
    addq    %r14, %r10               /* row_i_C += stride_C */
    jmp     outer_loop

outer_end:
    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size syrk, .-syrk
