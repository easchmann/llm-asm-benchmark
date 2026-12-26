.section .text
.global trmm
.type trmm, @function

trmm:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Register initialization */
    movq    %rdi, %rbx        /* RBX = m */
    movq    %rsi, %rbp        /* RBP = n */
    movq    %rcx, %r12        /* R12 = A (base) */
    movq    %r8,  %r13        /* R13 = B (base) */
    movsd   %xmm0, %xmm13     /* XMM13 = alpha (scalar) */
    vbroadcastsd %xmm13, %ymm14   /* YMM14 = alpha broadcast (4x) */

    /* Strides in bytes: stride_A = m*8, stride_B = n*8 */
    leaq    (,%rbx,8), %rsi   /* RSI = stride_A */
    leaq    (,%rbp,8), %r8    /* R8  = stride_B */

    /* Loop counters and base pointers */
    xorq    %rdi, %rdi        /* RDI = i = 0 */
    xorq    %r14, %r14        /* R14 = j_chunk / j (element index) */
    movq    %rbp, %rdx        /* RDX = vec_limit = n & -4 */
    andq    $-4, %rdx
    xorq    %r9,  %r9         /* R9  = i8 = i * 8 */
    movq    %r13, %r10        /* R10 = B_i_base = B + i * stride_B (starts at row 0) */

.outer_loop:
    cmpq    %rbx, %rdi
    jge     .done             /* if i >= m, exit */

    /* Compute A_col_base = A + (i+1)*stride_A + i8 */
    movq    %rdi, %rax
    imulq   %rsi, %rax        /* RAX = i * stride_A */
    addq    %r12, %rax        /* + A */
    addq    %rsi, %rax        /* + stride_A (for i+1) */
    addq    %r9,  %rax        /* + i8 */
    /* Now RAX holds A_col_base for this i */

    /* Vector loop (j_chunk = 0, 4, 8, ... < vec_limit) */
    testq   %rdx, %rdx
    jle     .scalar_loop      /* skip if vec_limit == 0 */
    xorq    %r14, %r14        /* j_chunk = 0 */

.vec_loop:
    /* Load B[i, j_chunk : j_chunk+3] into YMM0 */
    vmovupd 0(%r10,%r14,8), %ymm0

    /* Initialize running pointers for k-loop */
    movq    %rax, %r11                /* R11 = A_ptr = A_col_base */
    leaq    (%r10,%r8), %rcx          /* RCX = B_i_base + stride_B = B + (i+1)*stride_B */
    leaq    (%rcx,%r14,8), %rcx       /* RCX += j_chunk*8 */
    leaq    1(%rdi), %r15             /* R15 = k = i+1 */

.k_loop_vec:
    /* Load A[k,i] and broadcast to YMM1 */
    vbroadcastsd (%r11), %ymm1
    /* Load B[k, j_chunk : j_chunk+3] into YMM2 */
    vmovupd (%rcx), %ymm2
    /* Multiply: YMM3 = YMM1 * YMM2 */
    vmulpd  %ymm1, %ymm2, %ymm3
    /* Add: YMM0 += YMM3 */
    vaddpd  %ymm3, %ymm0, %ymm0

    /* Advance pointers */
    addq    %rsi, %r11        /* next row of A */
    addq    %r8,  %rcx        /* next row of B */
    incq    %r15
    cmpq    %rbx, %r15
    jl      .k_loop_vec

    /* Scale by alpha */
    vmulpd  %ymm14, %ymm0, %ymm0
    /* Store result */
    vmovupd %ymm0, 0(%r10,%r14,8)

    /* Next vector chunk */
    addq    $4, %r14
    cmpq    %rdx, %r14
    jl      .vec_loop

.scalar_loop:
    /* Scalar tail loop for remaining j (j = vec_limit .. n-1) */
    cmpq    %rbp, %r14
    jge     .outer_next       /* if j >= n, go to next i */

    /* Load B[i, j] into XMM0 */
    vmovsd  0(%r10,%r14,8), %xmm0

    /* Initialize running pointers for k-loop */
    movq    %rax, %r11                /* R11 = A_ptr = A_col_base */
    leaq    (%r10,%r8), %rcx          /* RCX = B_i_base + stride_B */
    leaq    (%rcx,%r14,8), %rcx       /* RCX += j*8 */
    leaq    1(%rdi), %r15             /* R15 = k = i+1 */

.k_loop_scalar:
    /* Load A[k,i] into XMM1 */
    vmovsd  (%r11), %xmm1
    /* Load B[k, j] into XMM2 */
    vmovsd  (%rcx), %xmm2
    /* Multiply: XMM3 = XMM1 * XMM2 */
    vmulsd  %xmm1, %xmm2, %xmm3
    /* Add: XMM0 += XMM3 */
    vaddsd  %xmm3, %xmm0, %xmm0

    /* Advance pointers */
    addq    %rsi, %r11
    addq    %r8,  %rcx
    incq    %r15
    cmpq    %rbx, %r15
    jl      .k_loop_scalar

    /* Scale by alpha */
    vmulsd  %xmm13, %xmm0, %xmm0
    /* Store result */
    vmovsd  %xmm0, 0(%r10,%r14,8)

    /* Next scalar element */
    incq    %r14
    cmpq    %rbp, %r14
    jl      .scalar_loop

.outer_next:
    /* Increment i and update dependent values */
    incq    %rdi
    addq    $8, %r9         /* i8 += 8 */
    addq    %r8,  %r10      /* B_i_base += stride_B */
    jmp     .outer_loop

.done:
    vzeroupper

    /* Epilogue: restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size trmm, .-trmm
