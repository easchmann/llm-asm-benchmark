/* gemver.S - x86-64 assembly implementation of gemver kernel */
/* Using AVX2 instructions (256-bit YMM registers) */
/* System V AMD64 ABI, GNU assembler, AT&T syntax */

.section .text
.globl gemver
.type gemver, @function
gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Allocate stack space for saved XMM6/XMM7 and alpha/beta */
    subq    $48, %rsp
    movups  %xmm6, (%rsp)          /* save xmm6 */
    movups  %xmm7, 16(%rsp)        /* save xmm7 */
    movsd   %xmm0, 32(%rsp)        /* store alpha */
    movsd   %xmm1, 40(%rsp)        /* store beta */

    /* Load arguments from stack (w, x, y, z) */
    /* After pushes and sub, original RSP = %rsp + 96 */
    movq    104(%rsp), %r13        /* w */
    movq    112(%rsp), %r14        /* x */
    movq    120(%rsp), %r15        /* y */
    movq    128(%rsp), %rbx        /* z */

    /* Register assignments:
       %r12 = n
       %rsi = A (base)
       %rdx = u1
       %rcx = v1
       %r8  = u2
       %r9  = v2
       %r10 = n*8 (row stride in bytes)
       %r11 = loop index i
       %rdi = row pointer for A (updated per row)
       %rax = loop index j / offset
       %rbp = vector loop counter
    */
    movq    %rdi, %r12             /* n */
    movq    %r12, %r10
    shlq    $3, %r10               /* n8 = n*8 */
    movq    %rsi, %rdi             /* row_ptr = A */
    xorq    %r11, %r11             /* i = 0 */

    /* ================================================================
     * Phase 1: A += u1*v1^T + u2*v2^T
     * ================================================================ */
.phase1_loop_i:
    cmpq    %r12, %r11
    jge     .phase1_done

    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%r11,8), %xmm0   /* u1[i] */
    vmovsd  (%r8,%r11,8), %xmm1    /* u2[i] */
    vbroadcastsd %xmm0, %ymm0      /* ymm0 = u1[i] */
    vbroadcastsd %xmm1, %ymm1      /* ymm1 = u2[i] */

    /* Vectorized inner loop over j (step 4) */
    xorq    %rax, %rax             /* j = 0 */
    movq    %r12, %rbp
    shrq    $2, %rbp               /* vec_count = n/4 */
    testq   %rbp, %rbp
    jz      .phase1_scalar_j

.phase1_vec_j:
    vmovupd (%rcx,%rax,8), %ymm2   /* v1[j:j+4] */
    vmovupd (%r9,%rax,8), %ymm3    /* v2[j:j+4] */
    vmulpd  %ymm0, %ymm2, %ymm2    /* v1 * u1[i] */
    vmulpd  %ymm1, %ymm3, %ymm3    /* v2 * u2[i] */
    vaddpd  %ymm3, %ymm2, %ymm2    /* u1*v1 + u2*v2 */
    vaddpd  (%rdi,%rax,8), %ymm2, %ymm2  /* + A[i][j] */
    vmovupd %ymm2, (%rdi,%rax,8)   /* store back to A */
    addq    $4, %rax
    decq    %rbp
    jnz     .phase1_vec_j

.phase1_scalar_j:
    cmpq    %r12, %rax
    jge     .phase1_next_i
    vmovsd  (%rcx,%rax,8), %xmm2   /* v1[j] */
    vmovsd  (%r9,%rax,8), %xmm3    /* v2[j] */
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rdi,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rax,8)
    incq    %rax
    jmp     .phase1_scalar_j

.phase1_next_i:
    addq    %r10, %rdi             /* row_ptr += n8 */
    incq    %r11
    jmp     .phase1_loop_i

.phase1_done:

    /* ================================================================
     * Phase 2: x = x + z + beta * (A^T * y)
     * ================================================================ */
    /* First, x += z */
    xorq    %rax, %rax
    movq    %r12, %rbp
    shrq    $2, %rbp
    testq   %rbp, %rbp
    jz      .xz_scalar
.xz_vec:
    vmovupd (%r14,%rax,8), %ymm0   /* x */
    vaddpd  (%rbx,%rax,8), %ymm0, %ymm0  /* + z */
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    decq    %rbp
    jnz     .xz_vec
.xz_scalar:
    cmpq    %r12, %rax
    jge     .xz_done
    vmovsd  (%r14,%rax,8), %xmm0
    vaddsd  (%rbx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)
    incq    %rax
    jmp     .xz_scalar
.xz_done:

    /* Load beta */
    movsd   40(%rsp), %xmm2        /* beta */

    /* Accumulate beta * A^T * y into x */
    movq    %rsi, %rdi             /* row_ptr = A */
    xorq    %r11, %r11             /* j = 0 */
.phase2_loop_j:
    cmpq    %r12, %r11
    jge     .phase2_done

    /* Load y[j], multiply by beta, broadcast */
    vmovsd  (%r15,%r11,8), %xmm0
    mulsd   %xmm2, %xmm0
    vbroadcastsd %xmm0, %ymm0      /* ymm0 = beta * y[j] */

    /* Inner loop over i (columns) */
    xorq    %rax, %rax
    movq    %r12, %rbp
    shrq    $2, %rbp
    testq   %rbp, %rbp
    jz      .phase2_scalar_i

.phase2_vec_i:
    vmovupd (%rdi,%rax,8), %ymm1   /* A[j][i:i+4] */
    vmulpd  %ymm0, %ymm1, %ymm1    /* * beta*y[j] */
    vaddpd  (%r14,%rax,8), %ymm1, %ymm1  /* + x[i] */
    vmovupd %ymm1, (%r14,%rax,8)
    addq    $4, %rax
    decq    %rbp
    jnz     .phase2_vec_i

.phase2_scalar_i:
    cmpq    %r12, %rax
    jge     .phase2_next_j
    vmovsd  (%rdi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r14,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)
    incq    %rax
    jmp     .phase2_scalar_i

.phase2_next_j:
    addq    %r10, %rdi             /* next row */
    incq    %r11
    jmp     .phase2_loop_j

.phase2_done:

    /* ================================================================
     * Phase 3: w = w + alpha * (A * x)
     * ================================================================ */
    xorq    %r11, %r11             /* i = 0 */
.phase3_loop_i:
    cmpq    %r12, %r11
    jge     .phase3_done

    /* Check if at least 4 rows remain */
    leaq    3(%r11), %rax
    cmpq    %r12, %rax
    jl      .phase3_four_rows

    /* Remainder rows (1, 2, or 3) */
    jmp     .phase3_remainder_loop

.phase3_four_rows:
    /* Compute pointers to four consecutive rows */
    movq    %r11, %rax
    imulq   %r10, %rax             /* i * n8 */
    movq    %rsi, %rdx
    addq    %rax, %rdx             /* row0 */
    movq    %rdx, %rcx
    addq    %r10, %rcx             /* row1 */
    movq    %rcx, %r8
    addq    %r10, %r8              /* row2 */
    movq    %r8, %r9
    addq    %r10, %r9              /* row3 */

    /* Zero accumulators (ymm0-ymm3) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Vectorized inner loop over j (step 4) */
    xorq    %rax, %rax
    movq    %r12, %rbp
    shrq    $2, %rbp
    testq   %rbp, %rbp
    jz      .phase3_4rows_scalar_j

.phase3_4rows_vec_j:
    vmovupd (%r14,%rax,8), %ymm4       /* x[j:j+4] */
    vmovupd (%rdx,%rax,8), %ymm5       /* row0 */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd (%rcx,%rax,8), %ymm5       /* row1 */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd (%r8,%rax,8), %ymm5        /* row2 */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd (%r9,%rax,8), %ymm5        /* row3 */
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %rax
    decq    %rbp
    jnz     .phase3_4rows_vec_j

.phase3_4rows_scalar_j:
    /* Horizontal sums of accumulators -> xmm0-xmm3 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3

    /* Scalar remainder for columns */
    cmpq    %r12, %rax
    jge     .phase3_4rows_store
.phase3_4rows_scalar_rem:
    vmovsd  (%r14,%rax,8), %xmm4       /* x[j] */
    vmovsd  (%rdx,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1
    vmovsd  (%r8,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %rax
    cmpq    %r12, %rax
    jl      .phase3_4rows_scalar_rem

.phase3_4rows_store:
    /* Reload alpha */
    movsd   32(%rsp), %xmm5        /* alpha */
    /* Multiply by alpha and add to w */
    mulsd   %xmm5, %xmm0
    mulsd   %xmm5, %xmm1
    mulsd   %xmm5, %xmm2
    mulsd   %xmm5, %xmm3
    vaddsd  (%r13,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r11,8)
    vaddsd  8(%r13,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r13,%r11,8)
    vaddsd  16(%r13,%r11,8), %xmm2, %xmm2
    vmovsd  %xmm2, 16(%r13,%r11,8)
    vaddsd  24(%r13,%r11,8), %xmm3, %xmm3
    vmovsd  %xmm3, 24(%r13,%r11,8)

    addq    $4, %r11
    jmp     .phase3_loop_i

/* Remainder rows (1, 2, or 3) handled one by one */
.phase3_remainder_loop:
    cmpq    %r12, %r11
    jge     .phase3_done

    /* Row pointer for current row */
    movq    %r11, %rax
    imulq   %r10, %rax
    movq    %rsi, %rdx
    addq    %rax, %rdx

    vxorpd  %ymm0, %ymm0, %ymm0        /* accumulator */

    xorq    %rax, %rax
    movq    %r12, %rbp
    shrq    $2, %rbp
    testq   %rbp, %rbp
    jz      .phase3_rem_scalar_j

.phase3_rem_vec_j:
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%rdx,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    addq    $4, %rax
    decq    %rbp
    jnz     .phase3_rem_vec_j

.phase3_rem_scalar_j:
    /* Horizontal sum */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    cmpq    %r12, %rax
    jge     .phase3_rem_store
.phase3_rem_scalar_rem:
    vmovsd  (%r14,%rax,8), %xmm4
    vmovsd  (%rdx,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rax
    cmpq    %r12, %rax
    jl      .phase3_rem_scalar_rem

.phase3_rem_store:
    /* Reload alpha */
    movsd   32(%rsp), %xmm5        /* alpha */
    mulsd   %xmm5, %xmm0
    vaddsd  (%r13,%r11,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r11,8)
    incq    %r11
    jmp     .phase3_remainder_loop

.phase3_done:

    /* Epilogue: restore registers and return */
    movups  (%rsp), %xmm6
    movups  16(%rsp), %xmm7
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
