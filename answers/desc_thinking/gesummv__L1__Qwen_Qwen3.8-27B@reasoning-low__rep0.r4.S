.code64
.text
.globl gesummv
.type gesummv, @function

gesummv:
    push   rbp
    mov    rbp, rsp
    push   r12
    push   r13
    push   r14
    push   r15

    mov    rax, rdi          # rax = n
    mov    r10, rsi          # r10 = A (running row pointer)
    mov    r11, rdx          # r11 = B (running row pointer)
    mov    r12, rcx          # r12 = tmp
    mov    r13, r8           # r13 = x
    mov    r14, r9           # r14 = y
    # xmm0 = alpha, xmm1 = beta
    mov    r15, rax          # r15 = row counter

.row_loop:
    mov    rsi, r13          # rsi = pointer into x
    mov    rcx, rax          # rcx = n (inner-loop count)

    vxorpd   ymm2, ymm2, ymm2  # acc_A = 0
    vxorpd   ymm4, ymm4, ymm4  # acc_B = 0

    # --- Vectorised inner loop: 4 doubles per iteration ---
    mov    r9, rcx
    shr    $2, r9            # r9 = n / 4

.inner_vec:
    vmovupd  ymm6, (r10)
    vmulpd   ymm6, ymm6, (rsi)
    vaddpd   ymm2, ymm2, ymm6

    vmovupd  ymm6, (r11)
    vmulpd   ymm6, ymm6, (rsi)
    vaddpd   ymm4, ymm4, ymm6

    add    $32, r10
    add    $32, r11
    add    $32, rsi
    dec    r9
    jnz    .inner_vec

    # --- Scalar remainder: 0 to 3 elements ---
    mov    r9, rcx
    and    $3, r9

.rem_loop:
    jz     .rem_done
    movsd  xmm6, (r10)
    mulsd  xmm6, (rsi)
    addsd  xmm2, xmm6
    movsd  xmm6, (r11)
    mulsd  xmm6, (rsi)
    addsd  xmm4, xmm6
    add    $8, r10
    add    $8, r11
    add    $8, rsi
    dec    r9
    jmp    .rem_loop

.rem_done:
    # Horizontal sum of ymm2 to get dot(A_row, x)
    vextractf128 xmm6, ymm2, 1
    vaddpd   xmm6, xmm6, xmm2
    movapd   xmm7, xmm6
    shufpd   $1, xmm7, xmm7
    vaddpd   xmm6, xmm6, xmm7
    # xmm6[0] = dot(A_row, x)
    movsd    xmm6, (r12)     # tmp[i] = sum_A
    movsd    xmm8, xmm6      # save sum_A

    # Horizontal sum of ymm4 to get dot(B_row, x)
    vextractf128 xmm6, ymm4, 1
    vaddpd   xmm6, xmm6, xmm4
    movapd   xmm7, xmm6
    shufpd   $1, xmm7, xmm7
    vaddpd   xmm6, xmm6, xmm7
    # xmm6[0] = dot(B_row, x)

    # y[i] = alpha * sum_A + beta * sum_B
    mulsd    xmm8, xmm0      # xmm8[0] = alpha * sum_A
    mulsd    xmm6, xmm1      # xmm6[0] = beta * sum_B
    addsd    xmm6, xmm8      # xmm6[0] = alpha*sum_A + beta*sum_B
    movsd    xmm6, (r14)     # y[i] = result

    add    $8, r12           # advance tmp
    add    $8, r14           # advance y

    dec    r15
    jnz    .row_loop

    vzeroupper
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbp
    ret

.size gesummv, .-gesummv
