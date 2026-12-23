.text
.globl gemver
.type gemver, @function
gemver:
    /* ---------- Prologue: save callee-saved registers ---------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ---------- Register assignment from arguments ---------- */
    movq    %rdi, %r12          /* r12 = n */
    movq    %rsi, %r13          /* r13 = A */
    movq    %rdx, %r14          /* r14 = u1 */
    movq    %rcx, %r15          /* r15 = v1 */
    movq    %r8,  %rbx          /* rbx = u2 */
    movq    %r9,  %rbp          /* rbp = v2 */

    /* Stack arguments (after 6 pushes, rsp offset = 48) */
    movq    56(%rsp), %r9       /* r9  = w */
    movq    64(%rsp), %rdi      /* rdi = x */
    movq    72(%rsp), %rsi      /* rsi = y */
    movq    80(%rsp), %r8       /* r8  = z */

    /* Row stride in bytes = n * 8 */
    leaq    (%r12,%r12,3), %r10 /* r10 = n*4 */
    shlq    $1, %r10            /* r10 = n*8 (row_stride) */

    /* Save alpha, beta from xmm0, xmm1 to xmm4, xmm5 */
    vmovapd %xmm0, %xmm4        /* xmm4 = alpha */
    vmovapd %xmm1, %xmm5        /* xmm5 = beta  */

    /* n4 = largest multiple of 4 <= n */
    movq    %r12, %rax
    andq    $-4, %rax           /* rax = n4 */

    /* ============================================================
     * Step 1: A = A + u1*v1^T + u2*v2^T   (rank-2 update)
     * ============================================================ */
    xorq    %rcx, %rcx          /* i = 0 */
    movq    %r13, %r11          /* r11 = row_ptr = A */

.L1_outer:
    /* Vectorized inner loop over j (step 4) */
    xorq    %rdx, %rdx          /* j = 0 */

.L1_vec_inner:
    cmpq    %rax, %rdx
    jge     .L1_scalar_inner

    /* Broadcast u1[i] and u2[i] */
    vbroadcastsd (%r14,%rcx,8), %ymm0   /* ymm0 = u1[i] */
    vbroadcastsd (%rbx,%rcx,8), %ymm1   /* ymm1 = u2[i] */

    /* Load v1[j:j+3] and v2[j:j+3] */
    vmovupd    (%r15,%rdx,8), %ymm2     /* ymm2 = v1 chunk */
    vmovupd    (%rbp,%rdx,8), %ymm3     /* ymm3 = v2 chunk */

    /* Compute update = u1[i]*v1 + u2[i]*v2 */
    vmulpd     %ymm0, %ymm2, %ymm2      /* ymm2 = u1[i]*v1 */
    vmulpd     %ymm1, %ymm3, %ymm3      /* ymm3 = u2[i]*v2 */
    vaddpd     %ymm3, %ymm2, %ymm2      /* ymm2 = update */

    /* Load A[i,j:j+3], add update, store */
    vmovupd    (%r11,%rdx,8), %ymm3     /* ymm3 = A chunk */
    vaddpd     %ymm2, %ymm3, %ymm3      /* ymm3 += update */
    vmovupd    %ymm3, (%r11,%rdx,8)     /* store */

    addq    $4, %rdx
    jmp     .L1_vec_inner

.L1_scalar_inner:
    /* Scalar remainder for j = n4 .. n-1 */
    movsd   (%r14,%rcx,8), %xmm2        /* xmm2 = u1[i] */
    movsd   (%rbx,%rcx,8), %xmm3        /* xmm3 = u2[i] */
    movq    %rax, %rdx                  /* j = n4 */

.L1_scalar_loop:
    cmpq    %r12, %rdx
    jge     .L1_scalar_done

    movsd   (%r15,%rdx,8), %xmm0        /* v1[j] */
    mulsd   %xmm2, %xmm0                /* u1[i]*v1[j] */
    movsd   (%rbp,%rdx,8), %xmm1        /* v2[j] */
    mulsd   %xmm3, %xmm1                /* u2[i]*v2[j] */
    addsd   %xmm1, %xmm0                /* update */

    movsd   (%r11,%rdx,8), %xmm1        /* A[i,j] */
    addsd   %xmm0, %xmm1                /* A[i,j] += update */
    movsd   %xmm1, (%r11,%rdx,8)        /* store */

    incq    %rdx
    jmp     .L1_scalar_loop

.L1_scalar_done:
    /* Next row */
    addq    %r10, %r11                  /* row_ptr += row_stride */
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .L1_outer

    /* ============================================================
     * Step 2: x = x + beta * A^T * y + z
     * ============================================================ */
    /* Outer loop over column chunks i_chunk = 0,4,8,... */
    xorq    %rcx, %rcx                  /* i_chunk = 0 */

.L2_vec_outer:
    cmpq    %rax, %rcx
    jge     .L2_scalar_outer

    /* Load x[i_chunk:i_chunk+3] and z[i_chunk:i_chunk+3] */
    vmovupd (%rdi,%rcx,8), %ymm2        /* ymm2 = x chunk */
    vmovupd (%r8,%rcx,8),  %ymm3        /* ymm3 = z chunk */
    vaddpd  %ymm3, %ymm2, %ymm2         /* ymm2 = x + z (accumulator) */

    /* Inner loop over rows j = 0 .. n-1 */
    movq    %r13, %r11                  /* row_ptr = A */
    xorq    %rdx, %rdx                  /* j = 0 */

.L2_vec_inner:
    cmpq    %r12, %rdx
    jge     .L2_vec_inner_done

    /* Load y[j], compute beta*y[j], broadcast */
    movsd   (%rsi,%rdx,8), %xmm0        /* y[j] */
    mulsd   %xmm5, %xmm0                /* beta * y[j] */
    vbroadcastsd %xmm0, %ymm0           /* ymm0 = beta*y[j] */

    /* Load A[j, i_chunk:i_chunk+3] */
    vmovupd (%r11,%rcx,8), %ymm1        /* A row chunk */

    /* Accumulate: acc += beta*y[j] * A_chunk */
    vfmadd231pd %ymm0, %ymm1, %ymm2     /* ymm2 += ymm0 * ymm1 */

    addq    %r10, %r11                  /* next row */
    incq    %rdx
    jmp     .L2_vec_inner

.L2_vec_inner_done:
    /* Store updated x chunk */
    vmovupd %ymm2, (%rdi,%rcx,8)

    addq    $4, %rcx
    jmp     .L2_vec_outer

.L2_scalar_outer:
    /* Scalar remainder for i = n4 .. n-1 */
    movq    %rax, %rcx                  /* i = n4 */

.L2_scalar_outer_loop:
    cmpq    %r12, %rcx
    jge     .L2_done

    movsd   (%rdi,%rcx,8), %xmm0        /* x[i] */
    addsd   (%r8,%rcx,8), %xmm0         /* + z[i] */

    movq    %r13, %r11                  /* row_ptr = A */
    xorq    %rdx, %rdx                  /* j = 0 */

.L2_scalar_inner_loop:
    cmpq    %r12, %rdx
    jge     .L2_scalar_inner_done

    movsd   (%rsi,%rdx,8), %xmm1        /* y[j] */
    mulsd   %xmm5, %xmm1                /* beta * y[j] */
    mulsd   (%r11,%rcx,8), %xmm1        /* * A[j,i] */
    addsd   %xmm1, %xmm0                /* accumulate */

    addq    %r10, %r11                  /* next row */
    incq    %rdx
    jmp     .L2_scalar_inner_loop

.L2_scalar_inner_done:
    movsd   %xmm0, (%rdi,%rcx,8)        /* store x[i] */
    incq    %rcx
    jmp     .L2_scalar_outer_loop

.L2_done:

    /* ============================================================
     * Step 3: w = w + alpha * A * x
     * ============================================================ */
    /* Outer loop over rows i = 0 .. n-1 */
    movq    %r13, %r11                  /* row_ptr = A */
    xorq    %rcx, %rcx                  /* i = 0 */

.L3_outer:
    cmpq    %r12, %rcx
    jge     .L3_done

    /* Vectorized inner loop over j (step 4) */
    vxorpd  %ymm0, %ymm0, %ymm0         /* ymm0 = accumulator (0) */
    xorq    %rdx, %rdx                  /* j = 0 */

.L3_vec_inner:
    cmpq    %rax, %rdx
    jge     .L3_scalar_inner

    vmovupd (%r11,%rdx,8), %ymm1        /* A[i, j:j+3] */
    vmovupd (%rdi,%rdx,8), %ymm2        /* x[j:j+3] */
    vfmadd231pd %ymm1, %ymm2, %ymm0     /* acc += A_chunk * x_chunk */

    addq    $4, %rdx
    jmp     .L3_vec_inner

.L3_scalar_inner:
    /* Horizontal sum of ymm0 (4 partial sums) */
    vextractf128 $1, %ymm0, %xmm1       /* high 128 bits */
    vaddpd  %xmm1, %xmm0, %xmm0         /* add low + high */
    vhaddpd %xmm0, %xmm0, %xmm0         /* hadd -> sum in low 64 bits */

    /* Scalar remainder for j = n4 .. n-1 */
    movq    %rax, %rdx                  /* j = n4 */

.L3_scalar_loop:
    cmpq    %r12, %rdx
    jge     .L3_scalar_done

    movsd   (%r11,%rdx,8), %xmm1        /* A[i,j] */
    mulsd   (%rdi,%rdx,8), %xmm1        /* * x[j] */
    addsd   %xmm1, %xmm0                /* accumulate */

    incq    %rdx
    jmp     .L3_scalar_loop

.L3_scalar_done:
    /* Multiply by alpha, add w[i], store */
    mulsd   %xmm4, %xmm0                /* * alpha */
    addsd   (%r9,%rcx,8), %xmm0         /* + w[i] */
    movsd   %xmm0, (%r9,%rcx,8)         /* store w[i] */

    /* Next row */
    addq    %r10, %r11                  /* row_ptr += row_stride */
    incq    %rcx
    jmp     .L3_outer

.L3_done:

    /* ---------- Epilogue: restore callee-saved registers ---------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
