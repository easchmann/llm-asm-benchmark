.text
.globl gemver
.type gemver, @function
.align 16
gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (w, x, y, z) after pushes:
       w at 48(%rsp), x at 56(%rsp), y at 64(%rsp), z at 72(%rsp) */
    movq    48(%rsp), %r10        /* w */
    movq    56(%rsp), %r11        /* x */
    movq    64(%rsp), %rbx        /* y */
    movq    72(%rsp), %r12        /* z */

    /* Registers on entry:
       rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
       xmm0 = alpha, xmm1 = beta */

    /* r15 = n & -4 (vector loop bound) */
    movq    %rdi, %r15
    andq    $-4, %r15

    /* Stride = 8*n, kept in r10 (overwrites w, which is saved on stack) */
    movq    %rdi, %r10
    salq    $3, %r10              /* r10 = 8*n */

    /* ------------------------------------------------------------------
     * Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ------------------------------------------------------------------ */
    movq    %rsi, %r13            /* current row of A */
    xorq    %r14, %r14            /* row index i */

.Lrow_loop1:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%r14,8), %xmm2  /* u1[i] */
    vmovsd  (%r8,%r14,8), %xmm3   /* u2[i] */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = u1[i] */
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = u2[i] */

    xorq    %rax, %rax            /* column index j */

.Lcol_loop1_vec:
    cmpq    %r15, %rax
    jge     .Lcol_loop1_scalar

    vmovupd (%rcx,%rax,8), %ymm4  /* v1[j:j+3] */
    vmovupd (%r9,%rax,8), %ymm5   /* v2[j:j+3] */
    vmovupd (%r13,%rax,8), %ymm6  /* A[i][j:j+3] */

    vmulpd  %ymm2, %ymm4, %ymm4   /* u1[i]*v1 */
    vmulpd  %ymm3, %ymm5, %ymm5   /* u2[i]*v2 */
    vaddpd  %ymm4, %ymm5, %ymm4   /* u1*v1 + u2*v2 */
    vaddpd  %ymm6, %ymm4, %ymm6   /* A + ... */
    vmovupd %ymm6, (%r13,%rax,8)  /* store back */

    addq    $4, %rax
    jmp     .Lcol_loop1_vec

.Lcol_loop1_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_loop1_end

    vmovsd  (%rcx,%rax,8), %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmovsd  (%r13,%rax,8), %xmm6
    vmulsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm4, %xmm5, %xmm4
    vaddsd  %xmm6, %xmm4, %xmm6
    vmovsd  %xmm6, (%r13,%rax,8)

    addq    $1, %rax
    jmp     .Lcol_loop1_scalar

.Lrow_loop1_end:
    addq    %r10, %r13            /* advance to next row (stride) */
    addq    $1, %r14
    cmpq    %rdi, %r14
    jl      .Lrow_loop1

    /* ------------------------------------------------------------------
     * Step 2: x += beta * A^T * y
     * ------------------------------------------------------------------ */
    movq    %rsi, %r13            /* reset to A base */
    xorq    %r14, %r14            /* row index j */

.Lrow_loop2:
    vmovsd  (%rbx,%r14,8), %xmm2  /* y[j] */
    vmulsd  %xmm1, %xmm2, %xmm2   /* beta * y[j] */
    vbroadcastsd %xmm2, %ymm2     /* broadcast t = beta*y[j] */

    xorq    %rax, %rax            /* column index i */

.Lcol_loop2_vec:
    cmpq    %r15, %rax
    jge     .Lcol_loop2_scalar

    vmovupd (%r13,%rax,8), %ymm3  /* A[j][i:i+3] */
    vmovupd (%r11,%rax,8), %ymm4  /* x[i:i+3] */
    vmulpd  %ymm2, %ymm3, %ymm3   /* t * A_row */
    vaddpd  %ymm3, %ymm4, %ymm4   /* x += ... */
    vmovupd %ymm4, (%r11,%rax,8)  /* store x */

    addq    $4, %rax
    jmp     .Lcol_loop2_vec

.Lcol_loop2_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_loop2_end

    vmovsd  (%r13,%rax,8), %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    addq    $1, %rax
    jmp     .Lcol_loop2_scalar

.Lrow_loop2_end:
    addq    %r10, %r13            /* next row */
    addq    $1, %r14
    cmpq    %rdi, %r14
    jl      .Lrow_loop2

    /* ------------------------------------------------------------------
     * Step 3: x += z
     * ------------------------------------------------------------------ */
    xorq    %rax, %rax

.Lvec_loop3:
    cmpq    %r15, %rax
    jge     .Lscalar_loop3

    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Lvec_loop3

.Lscalar_loop3:
    cmpq    %rdi, %rax
    jge     .Lend_loop3

    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    addq    $1, %rax
    jmp     .Lscalar_loop3

.Lend_loop3:

    /* ------------------------------------------------------------------
     * Step 4: w += alpha * A * x
     * ------------------------------------------------------------------ */
    /* Reload w from stack (still at 48(%rsp)) */
    movq    48(%rsp), %r10        /* w */
    /* Recompute stride in r9 */
    movq    %rdi, %r9
    salq    $3, %r9               /* r9 = 8*n */

    movq    %rsi, %r13            /* A base */
    xorq    %r14, %r14            /* row index i */

.Lrow_loop4:
    vxorpd  %ymm4, %ymm4, %ymm4   /* vector accumulator */
    vxorpd  %xmm7, %xmm7, %xmm7   /* scalar accumulator */
    xorq    %rax, %rax            /* column index j */

.Lcol_loop4_vec:
    cmpq    %r15, %rax
    jge     .Lcol_loop4_scalar

    vmovupd (%r13,%rax,8), %ymm5  /* A[i][j:j+3] */
    vmovupd (%r11,%rax,8), %ymm6  /* x[j:j+3] */
    vmulpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rax
    jmp     .Lcol_loop4_vec

.Lcol_loop4_scalar:
    cmpq    %rdi, %rax
    jge     .Ldot_done

    vmovsd  (%r13,%rax,8), %xmm5
    vmovsd  (%r11,%rax,8), %xmm6
    vmulsd  %xmm5, %xmm6, %xmm5
    vaddsd  %xmm5, %xmm7, %xmm7
    addq    $1, %rax
    jmp     .Lcol_loop4_scalar

.Ldot_done:
    /* Horizontal sum of ymm4 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4   /* sum in low 64 bits of xmm4 */
    vaddsd  %xmm7, %xmm4, %xmm4   /* add scalar tail */

    vmulsd  %xmm0, %xmm4, %xmm4   /* alpha * dot */

    vmovsd  (%r10,%r14,8), %xmm5  /* w[i] */
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r10,%r14,8)  /* store w[i] */

    addq    %r9, %r13             /* next row (stride) */
    addq    $1, %r14
    cmpq    %rdi, %r14
    jl      .Lrow_loop4

    /* Epilogue */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
