.text
.align 16
.globl gemver
.type gemver, @function

gemver:
    /* Register mapping (System V AMD64 ABI):
     * rdi  = n
     * xmm0 = alpha
     * xmm1 = beta
     * rsi  = A
     * rdx  = u1
     * rcx  = v1
     * r8   = u2
     * r9   = v2
     * [rsp+8]  = w
     * [rsp+16] = x
     * [rsp+24] = y
     * [rsp+32] = z
     */

    /* Prologue: save callee-saved registers */
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load stack arguments into registers */
    movq    56(%rsp), %r10    /* w  (8+6*8=56) */
    movq    64(%rsp), %r11    /* x  (8+7*8=64) */
    movq    72(%rsp), %r12    /* y  (8+8*8=72) */
    movq    80(%rsp), %r13    /* z  (8+9*8=80) */

    /* Copy n to rbx, setup r14 as A pointer */
    movq    %rdi, %rbx        /* rbx = n */
    movq    %rsi, %r14        /* r14 = A */

    /* Broadcast alpha and beta to ymm registers */
    vbroadcastsd %xmm0, %ymm5         /* ymm5 = alpha */
    vbroadcastsd %xmm1, %ymm6         /* ymm6 = beta */

    /* Save v1, v2 pointers to callee-saved regs */
    movq    %rcx, %r15        /* r15 = v1 */
    movq    %r9, %rbp         /* rbp = v2 */

    /* ================================================================
     * Step 1: Update A with outer products
     * A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
     * ================================================================ */
    xorq    %rax, %rax            /* i = 0 */
.L_i_loop:
    /* Broadcast u1[i], u2[i] */
    vmovsd  (%rdx,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0      /* ymm0 = u1[i] */
    vmovsd  (%r8,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1      /* ymm1 = u2[i] */

    /* Row pointer A[i] = A + i*n*8 */
    leaq    (%r14,%rax,8), %rsi
    imulq   %rbx, %rsi            /* rsi = A + i*n*8 */

    xorq    %rcx, %rcx            /* j = 0 */
.L_j_loop_vec:
    cmpq    %rbx, %rcx
    jae     .L_j_loop_scalar

    /* Load v1[j:j+3], v2[j:j+3] */
    vmovupd (%r15,%rcx,8), %ymm2   /* v1 */
    vmovupd (%rbp,%rcx,8), %ymm3   /* v2 */

    /* Compute u1[i]*v1 + u2[i]*v2 */
    vmulpd  %ymm0, %ymm2, %ymm2    /* ymm2 = u1[i]*v1 */
    vmulpd  %ymm1, %ymm3, %ymm3    /* ymm3 = u2[i]*v2 */
    vaddpd  %ymm3, %ymm2, %ymm2    /* ymm2 = outer product sum */

    /* Load A[i][j:j+3], add, store */
    vmovupd (%rsi,%rcx,8), %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .L_j_loop_vec

.L_j_loop_scalar:
    cmpq    %rbx, %rcx
    jae     .L_i_loop_next
    /* Scalar remainder */
    vmovsd  (%r15,%rcx,8), %xmm2   /* v1[j] */
    vmovsd  (%rbp,%rcx,8), %xmm3   /* v2[j] */
    vmulsd  %xmm0, %xmm2, %xmm2    /* u1[i]*v1[j] */
    vmulsd  %xmm1, %xmm3, %xmm3    /* u2[i]*v2[j] */
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rsi,%rcx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .L_j_loop_scalar

.L_i_loop_next:
    incq    %rax
    cmpq    %rbx, %rax
    jne     .L_i_loop

    /* ================================================================
     * Step 2: x = x + beta * A^T * y + z
     * We compute tmp = beta * A^T * y, then x += tmp + z
     * We'll accumulate tmp in a local array on stack (size n*8).
     * ================================================================ */

    /* Allocate temp array on stack: n * 8 bytes, align to 32 */
    movq    %rbx, %rax
    shlq    $3, %rax            /* n*8 */
    addq    $31, %rax
    andq    $-32, %rax          /* align 32 */
    subq    %rax, %rsp          /* allocate */
    movq    %rsp, %rdi          /* rdi = tmp array */

    /* Initialize tmp to zero */
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx
.L_tmp_zero_vec:
    cmpq    %rbx, %rcx
    jae     .L_tmp_zero_scalar
    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .L_tmp_zero_vec
.L_tmp_zero_scalar:
    cmpq    %rbx, %rcx
    jae     .L_tmp_zero_done
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_tmp_zero_scalar
.L_tmp_zero_done:

    /* Compute tmp[j] = sum_i A[i][j] * y[i]  (A^T * y) */
    /* Loop over i */
    xorq    %rax, %rax            /* i = 0 */
.L_aty_i:
    /* Broadcast y[i] */
    vmovsd  (%r12,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0     /* ymm0 = y[i] */

    /* Row pointer A[i] = A + i*n*8 */
    leaq    (%r14,%rax,8), %rsi
    imulq   %rbx, %rsi            /* rsi = A + i*n*8 */

    xorq    %rcx, %rcx            /* j = 0 */
.L_aty_j_vec:
    cmpq    %rbx, %rcx
    jae     .L_aty_j_scalar

    /* Load A[i][j:j+3] */
    vmovupd (%rsi,%rcx,8), %ymm1
    /* Multiply by y[i] */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Load tmp[j:j+3], add, store */
    vmovupd (%rdi,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rcx,8)

    addq    $4, %rcx
    jmp     .L_aty_j_vec

.L_aty_j_scalar:
    cmpq    %rbx, %rcx
    jae     .L_aty_i_next
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%rdi,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_aty_j_scalar

.L_aty_i_next:
    incq    %rax
    cmpq    %rbx, %rax
    jne     .L_aty_i

    /* Now tmp = A^T * y. Compute x = x + beta * tmp + z */
    xorq    %rcx, %rcx
.L_x_update_vec:
    cmpq    %rbx, %rcx
    jae     .L_x_update_scalar

    vmovupd (%rdi,%rcx,8), %ymm0      /* tmp */
    vmulpd  %ymm6, %ymm0, %ymm0       /* beta * tmp */
    vmovupd (%r11,%rcx,8), %ymm1      /* x */
    vmovupd (%r13,%rcx,8), %ymm2      /* z */
    vaddpd  %ymm1, %ymm0, %ymm0       /* beta*tmp + x */
    vaddpd  %ymm2, %ymm0, %ymm0       /* + z */
    vmovupd %ymm0, (%r11,%rcx,8)      /* store x */

    addq    $4, %rcx
    jmp     .L_x_update_vec

.L_x_update_scalar:
    cmpq    %rbx, %rcx
    jae     .L_x_update_done
    vmovsd  (%rdi,%rcx,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0       /* beta * tmp */
    vaddsd  (%r11,%rcx,8), %xmm0, %xmm0      /* + x */
    vaddsd  (%r13,%rcx,8), %xmm0, %xmm0      /* + z */
    vmovsd  %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L_x_update_scalar

.L_x_update_done:

    /* Deallocate temp array */
    addq    %rax, %rsp

    /* ================================================================
     * Step 3: w = w + alpha * A * x   (x is updated)
     * ================================================================ */
    /* Loop over i */
    xorq    %rax, %rax            /* i = 0 */
.L_axy_i:
    /* Row pointer A[i] = A + i*n*8 */
    leaq    (%r14,%rax,8), %rsi
    imulq   %rbx, %rsi            /* rsi = A + i*n*8 */

    /* Accumulate dot product in ymm0 (4 lanes) */
    vxorpd  %ymm0, %ymm0, %ymm0   /* accumulator = 0 */

    xorq    %rcx, %rcx            /* j = 0 */
.L_axy_j_vec:
    cmpq    %rbx, %rcx
    jae     .L_axy_j_scalar

    vmovupd (%rsi,%rcx,8), %ymm1      /* A[i][j:j+3] */
    vmovupd (%r11,%rcx,8), %ymm2      /* x[j:j+3] */
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .L_axy_j_vec

.L_axy_j_scalar:
    cmpq    %rbx, %rcx
    jae     .L_axy_hadd
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  (%r11,%rcx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0       /* add to low lane */
    incq    %rcx
    jmp     .L_axy_j_scalar

.L_axy_hadd:
    /* Horizontal sum of ymm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    /* Now xmm0[0] = sum */
    vmulsd  %xmm5, %xmm0, %xmm1       /* alpha * sum */
    vaddsd  (%r10,%rax,8), %xmm1, %xmm1      /* + w[i] */
    vmovsd  %xmm1, (%r10,%rax,8)      /* store w[i] */

    incq    %rax
    cmpq    %rbx, %rax
    jne     .L_axy_i

    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
