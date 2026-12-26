.section .text
.globl gemver
.type gemver, @function
gemver:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments (w, x, y, z) into registers */
    movq    48(%rsp), %r10        /* w */
    movq    56(%rsp), %r11        /* x */
    movq    64(%rsp), %rbx        /* y */
    movq    72(%rsp), %r12        /* z */

    /* rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2 */
    /* xmm0 = alpha, xmm1 = beta */

    /* Compute n & -4 for vector loop bounds */
    movq    %rdi, %r15
    andq    $-4, %r15             /* r15 = n & -4 */

    /* ------------------------------------------------------------------ */
    /* Step 1: A += u1 * v1^T + u2 * v2^T                                 */
    /* ------------------------------------------------------------------ */
    xorq    %r14, %r14            /* row index i = 0 */
    movq    %rsi, %r13            /* r13 = current row of A */
.Lrow_update:
    /* Broadcast u1[i] and u2[i] */
    vmovsd  (%rdx,%r14,8), %xmm2
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = u1[i] */
    vbroadcastsd %xmm3, %ymm3     /* ymm3 = u2[i] */

    xorq    %rax, %rax            /* column index j = 0 */
.Lcol_update_vec:
    /* Load v1[j:j+3] and v2[j:j+3] */
    vmovupd (%rcx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm5

    /* Compute u1[i]*v1 + u2[i]*v2 */
    vmulpd  %ymm2, %ymm4, %ymm6   /* ymm6 = u1[i] * v1 */
    vmulpd  %ymm3, %ymm5, %ymm7   /* ymm7 = u2[i] * v2 */
    vaddpd  %ymm7, %ymm6, %ymm6   /* ymm6 = u1*v1 + u2*v2 */

    /* Load A[i][j:j+3], add, store */
    vmovupd (%r13,%rax,8), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rax,8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .Lcol_update_vec

    /* Scalar tail for columns */
.Lcol_update_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_update_done
    movsd   (%rcx,%rax,8), %xmm4
    movsd   (%r9,%rax,8), %xmm5
    mulsd   %xmm2, %xmm4
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    addsd   (%r13,%rax,8), %xmm4
    movsd   %xmm4, (%r13,%rax,8)
    addq    $1, %rax
    jmp     .Lcol_update_scalar

.Lrow_update_done:
    addq    $1, %r14
    leaq    (%r13,%rdi,8), %r13   /* r13 += n*8 (next row) */
    cmpq    %rdi, %r14
    jl      .Lrow_update

    /* ------------------------------------------------------------------ */
    /* Step 2: x += beta * A^T * y                                        */
    /* ------------------------------------------------------------------ */
    /* Broadcast beta to ymm1 for multiplication with y[r] */
    vbroadcastsd %xmm1, %ymm1     /* ymm1 = beta */

    xorq    %r14, %r14            /* row r = 0 */
    movq    %rsi, %r13            /* r13 = A row pointer */
.Lrow_aty:
    /* Load y[r], multiply by beta, broadcast */
    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2   /* xmm2 = beta * y[r] */
    vbroadcastsd %xmm2, %ymm2     /* ymm2 = beta*y[r] */

    xorq    %rax, %rax            /* column c = 0 */
.Lcol_aty_vec:
    /* Load x[c:c+3] and A[r][c:c+3] */
    vmovupd (%r11,%rax,8), %ymm3
    vmovupd (%r13,%rax,8), %ymm4

    /* x += (beta*y[r]) * A[r][c] */
    vmulpd  %ymm2, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jl      .Lcol_aty_vec

    /* Scalar tail for columns */
.Lcol_aty_scalar:
    cmpq    %rdi, %rax
    jge     .Lrow_aty_done
    movsd   (%r13,%rax,8), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   (%r11,%rax,8), %xmm4
    movsd   %xmm4, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Lcol_aty_scalar

.Lrow_aty_done:
    addq    $1, %r14
    leaq    (%r13,%rdi,8), %r13   /* next row of A */
    cmpq    %rdi, %r14
    jl      .Lrow_aty

    /* ------------------------------------------------------------------ */
    /* Step 3: x += z                                                     */
    /* ------------------------------------------------------------------ */
    xorq    %rax, %rax
.Lx_add_z_vec:
    cmpq    %r15, %rax
    jge     .Lx_add_z_scalar
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lx_add_z_vec

.Lx_add_z_scalar:
    cmpq    %rdi, %rax
    jge     .Lx_add_z_done
    movsd   (%r11,%rax,8), %xmm2
    addsd   (%r12,%rax,8), %xmm2
    movsd   %xmm2, (%r11,%rax,8)
    addq    $1, %rax
    jmp     .Lx_add_z_scalar

.Lx_add_z_done:

    /* ------------------------------------------------------------------ */
    /* Step 4: w += alpha * A * x                                         */
    /* ------------------------------------------------------------------ */
    /* Broadcast alpha to ymm0 */
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = alpha */

    xorq    %r14, %r14            /* row i = 0 */
    movq    %rsi, %r13            /* r13 = A row pointer */
.Lrow_ax:
    /* Initialize dot product accumulator (4 lanes) to zero */
    vxorpd  %ymm2, %ymm2, %ymm2   /* ymm2 = partial sums */

    xorq    %rax, %rax            /* column j = 0 */
.Lcol_ax_vec:
    cmpq    %r15, %rax
    jge     .Lcol_ax_scalar
    vmovupd (%r13,%rax,8), %ymm3  /* A[i][j:j+3] */
    vmovupd (%r11,%rax,8), %ymm4  /* x[j:j+3] */
    vmulpd  %ymm3, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lcol_ax_vec

.Lcol_ax_scalar:
    cmpq    %rdi, %rax
    jge     .Lcol_ax_done
    movsd   (%r13,%rax,8), %xmm3
    mulsd   (%r11,%rax,8), %xmm3
    /* Add to lane 0 of ymm2 */
    vaddsd  %xmm3, %xmm2, %xmm2
    addq    $1, %rax
    jmp     .Lcol_ax_scalar

.Lcol_ax_done:
    /* Horizontal sum of ymm2 (4 lanes) */
    vextractf128 $1, %ymm2, %xmm3     /* high 128 bits */
    vaddpd  %xmm3, %xmm2, %xmm2       /* add high to low */
    vhaddpd %xmm2, %xmm2, %xmm2       /* horizontal add within low 128 */
    /* Now xmm2[0] contains the dot product */
    vmulsd  %xmm0, %xmm2, %xmm2       /* multiply by alpha */
    addsd   (%r10,%r14,8), %xmm2      /* add w[i] */
    movsd   %xmm2, (%r10,%r14,8)      /* store w[i] */

    addq    $1, %r14
    leaq    (%r13,%rdi,8), %r13       /* next row of A */
    cmpq    %rdi, %r14
    jl      .Lrow_ax

    /* ------------------------------------------------------------------ */
    /* Epilogue                                                            */
    /* ------------------------------------------------------------------ */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
