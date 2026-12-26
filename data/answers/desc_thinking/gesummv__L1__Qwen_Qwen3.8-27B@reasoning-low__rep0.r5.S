.code64
.text
.globl gesummv
.type gesummv, @function

gesummv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15          # r15 = n
    movq    %rsi, %r12          # r12 = A (running row pointer)
    movq    %rdx, %r13          # r13 = B (running row pointer)
    movq    %rcx, %r14          # r14 = tmp
    movq    %r8, %r11           # r11 = x
    movq    %r9, %r10           # r10 = y
    # xmm0 = alpha, xmm1 = beta

.row_loop:
    movq    %r11, %rsi          # rsi = pointer into x
    movq    %r15, %rcx          # rcx = n (inner-loop count)

    vxorpd  %ymm2, %ymm2, %ymm2  # acc_A = 0
    vxorpd  %ymm4, %ymm4, %ymm4  # acc_B = 0

    # --- Vectorised inner loop: 4 doubles per iteration ---
    movq    %rcx, %r9
    shrq    $2, %r9            # r9 = n / 4

.inner_vec:
    vmovupd %ymm6, (%r12)
    vmulpd  %ymm6, (%rsi), %ymm6
    vaddpd  %ymm2, %ymm6, %ymm2

    vmovupd %ymm7, (%r13)
    vmulpd  %ymm7, (%rsi), %ymm7
    vaddpd  %ymm4, %ymm7, %ymm4

    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %rsi
    decq    %r9
    jnz     .inner_vec

    # --- Scalar remainder: 0 to 3 elements ---
    movq    %rcx, %r9
    andq    $3, %r9

.rem_loop:
    jz      .rem_done
    movsd   %xmm6, (%r12)
    mulsd   %xmm6, (%rsi)
    addsd   %xmm2, %xmm6
    movsd   %xmm6, (%r13)
    mulsd   %xmm6, (%rsi)
    addsd   %xmm4, %xmm6
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %rsi
    decq    %r9
    jmp     .rem_loop

.rem_done:
    # Horizontal sum of ymm2 -> xmm2[0] = dot(A_row, x)
    vextractf128 %xmm6, %ymm2, 1
    vaddpd   %xmm2, %xmm6, %xmm2
    movapd   %xmm7, %xmm2
    shufpd   $1, %xmm7, %xmm7
    vaddpd   %xmm2, %xmm2, %xmm7

    # Horizontal sum of ymm4 -> xmm4[0] = dot(B_row, x)
    vextractf128 %xmm6, %ymm4, 1
    vaddpd   %xmm4, %xmm6, %xmm4
    movapd   %xmm7, %xmm4
    shufpd   $1, %xmm7, %xmm7
    vaddpd   %xmm4, %xmm4, %xmm7

    # Store tmp[i] = sum_A
    movsd    %xmm2, (%r14)

    # y[i] = alpha * sum_A + beta * sum_B
    mulsd    %xmm0, %xmm2
    mulsd    %xmm1, %xmm4
    addsd    %xmm4, %xmm2
    movsd    %xmm2, (%r10)

    addq    $8, %r14           # advance tmp
    addq    $8, %r10           # advance y

    decq    %r15
    jnz     .row_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

.size gesummv, .-gesummv
