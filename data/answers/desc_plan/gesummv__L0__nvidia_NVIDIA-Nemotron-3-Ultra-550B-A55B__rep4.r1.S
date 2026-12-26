.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* Register setup */
    movq    %rdi, %rbx        /* RBX = n (outer loop counter) */
    movq    %rdi, %r12        /* R12 = n (scalar loop bound) */
    movq    %rdi, %r13        /* R13 = n */
    andq    $-4, %r13         /* R13 = n_vec = n & ~3 (vector loop bound) */
    leaq    (,%rdi,8), %r11   /* R11 = n * 8 (row stride in bytes) */

    /* Arguments per System V AMD64 ABI:
       RSI = A, RDX = B, RCX = tmp, R8 = x, R9 = y
       XMM0 = alpha, XMM1 = beta */

.Louter_loop:
    /* Zero vector accumulators for tmp[i] (YMM2) and y[i] (YMM3) */
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    /* Zero scalar accumulators for remainder loop */
    vxorpd  %xmm4, %xmm4, %xmm4   /* tmp scalar sum */
    vxorpd  %xmm5, %xmm5, %xmm5   /* y scalar sum */
    xorq    %r10, %r10            /* j = 0 */

    /* Vectorized inner loop (4 doubles per iteration) */
    testq   %r13, %r13
    jz      .Lscalar_loop

.Lvec_loop:
    /* Load x[j..j+3] */
    vmovupd (%r8,%r10,8), %ymm4
    /* Load A[i*n + j .. i*n + j+3], multiply by x, accumulate into tmp_acc (YMM2) */
    vmovupd (%rsi,%r10,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    /* Load B[i*n + j .. i*n + j+3], multiply by x, accumulate into y_acc (YMM3) */
    vmovupd (%rdx,%r10,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3

    addq    $4, %r10
    cmpq    %r13, %r10
    jl      .Lvec_loop

    /* Scalar remainder loop */
.Lscalar_loop:
    cmpq    %r12, %r10
    jge     .Lreduce

    /* tmp[i] += A[i*n + j] * x[j] */
    vmovsd  (%rsi,%r10,8), %xmm6
    vmulsd  (%r8,%r10,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm4, %xmm4
    /* y[i] += B[i*n + j] * x[j] */
    vmovsd  (%rdx,%r10,8), %xmm6
    vmulsd  (%r8,%r10,8), %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    addq    $1, %r10
    jmp     .Lscalar_loop

    /* Horizontal reduction of YMM2 and YMM3 to scalar sums in XMM2, XMM3 */
.Lreduce:
    /* Reduce YMM2 (tmp_acc) */
    vextractf128 $1, %ymm2, %xmm6
    vaddpd       %xmm6, %xmm2, %xmm2
    vhaddpd      %xmm2, %xmm2, %xmm2
    /* Add scalar remainder */
    vaddsd       %xmm4, %xmm2, %xmm2

    /* Reduce YMM3 (y_acc) */
    vextractf128 $1, %ymm3, %xmm6
    vaddpd       %xmm6, %xmm3, %xmm3
    vhaddpd      %xmm3, %xmm3, %xmm3
    /* Add scalar remainder */
    vaddsd       %xmm5, %xmm3, %xmm3

    /* Store tmp[i] = tmp_sum */
    vmovsd  %xmm2, (%rcx)

    /* y[i] = alpha * tmp[i] + beta * y_acc_sum */
    vmulsd  %xmm0, %xmm2, %xmm2   /* xmm2 = alpha * tmp_sum */
    vmulsd  %xmm1, %xmm3, %xmm3   /* xmm3 = beta * y_sum */
    vaddsd  %xmm3, %xmm2, %xmm2   /* xmm2 = y[i] */

    /* Store y[i] */
    vmovsd  %xmm2, (%r9)

    /* Advance to next row */
    addq    %r11, %rsi            /* A += n*8 */
    addq    %r11, %rdx            /* B += n*8 */
    addq    $8, %rcx              /* tmp += 8 */
    addq    $8, %r9               /* y += 8 */

    /* Decrement outer loop counter */
    decq    %rbx
    jnz     .Louter_loop

.Ldone:
    vzeroupper
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
