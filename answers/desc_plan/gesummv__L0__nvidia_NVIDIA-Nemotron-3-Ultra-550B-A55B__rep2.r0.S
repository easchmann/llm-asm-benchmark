/* gesummv.S - AVX2 implementation of gesummv */
.section .text
.global gesummv
.type gesummv, @function

gesummv:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    /* Argument setup */
    movq    %rdi, %rbx            /* n -> rbx (outer loop counter) */

    /* Broadcast alpha and beta to all lanes of YMM2/YMM3 */
    vbroadcastsd    %xmm0, %ymm2   /* alpha */
    vbroadcastsd    %xmm1, %ymm3   /* beta */

    /* row_stride = n * 8 (bytes) */
    leaq    (,%rbx,8), %r10

    /* vec_iters = n / 4 */
    movq    %rbx, %rax
    shrq    $2, %rax
    movq    %rax, %r12

    /* rem = n % 4 */
    movq    %rbx, %r13
    andq    $3, %r13

outer_loop:
    /* Clear accumulators for A*x and B*x */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1

    /* Reset pointer to x vector */
    movq    %r8, %rax

    /* Vectorized inner loop (4 doubles per iteration) */
    movq    %r12, %r11
    testq   %r11, %r11
    jz      vector_loop_done

vector_loop:
    /* Load 4 elements from A row */
    vmovupd (%rsi), %ymm5
    /* Load 4 elements from x */
    vmovupd (%rax), %ymm4
    /* acc_A += A * x */
    vfmadd231pd %ymm5, %ymm4, %ymm0

    /* Load 4 elements from B row */
    vmovupd (%rdx), %ymm5
    /* acc_B += B * x (reuse x in ymm4) */
    vfmadd231pd %ymm5, %ymm4, %ymm1

    /* Advance pointers by 32 bytes (4 doubles) */
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $32, %rax

    decq    %r11
    jnz     vector_loop

vector_loop_done:
    /* Scalar remainder loop (1-3 elements) */
    movq    %r13, %r11
    testq   %r11, %r11
    jz      remainder_done

remainder_loop:
    /* acc_A += A[i,j] * x[j] (accumulate into lane 0) */
    movsd   (%rsi), %xmm4
    mulsd   (%rax), %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    /* acc_B += B[i,j] * x[j] */
    movsd   (%rdx), %xmm4
    mulsd   (%rax), %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1

    addq    $8, %rsi
    addq    $8, %rdx
    addq    $8, %rax

    decq    %r11
    jnz     remainder_loop

remainder_done:
    /* Horizontal reduction of acc_A (ymm0) -> xmm0 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    /* Horizontal reduction of acc_B (ymm1) -> xmm1 */
    vextractf128 $1, %ymm1, %xmm4
    vaddpd  %xmm4, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1

    /* xmm0 = tmp[i] = sum(A[i,:]*x) */
    /* xmm1 = y_acc = sum(B[i,:]*x) */

    /* Store tmp[i] */
    movsd   %xmm0, (%rcx)

    /* y[i] = alpha * tmp[i] + beta * y_acc */
    vmulsd  %xmm2, %xmm0, %xmm0      /* xmm0 = alpha * tmp[i] */
    vmulsd  %xmm3, %xmm1, %xmm1      /* xmm1 = beta * y_acc */
    vaddsd  %xmm0, %xmm1, %xmm1      /* xmm1 = alpha*tmp + beta*y_acc */

    /* Store y[i] */
    movsd   %xmm1, (%r9)

    /* Advance to next row */
    addq    %r10, %rsi      /* A += row_stride */
    addq    %r10, %rdx      /* B += row_stride */
    addq    $8, %rcx        /* tmp += 8 */
    addq    $8, %r9         /* y += 8 */

    /* Decrement outer loop counter */
    decq    %rbx
    jnz     outer_loop

    /* Epilogue */
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gesummv, .-gesummv
