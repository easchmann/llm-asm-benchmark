    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Register usage:
    #   rdi = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi = A
    #   rdx = B
    #   rcx = tmp
    #   r8  = x
    #   r9  = y
    #
    # We will use r10 as loop index, r11 as inner loop index
    # r12 = n (preserved)
    # r13 = A row pointer
    # r14 = B row pointer
    # r15 = tmp row pointer

    push rbp
    mov rbp, rsp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 8            # align stack to 16 bytes

    mov r12, rdi          # n
    mov r13, rsi          # A
    mov r14, rdx          # B
    mov r15, rcx          # tmp

    # Broadcast alpha and beta into ymm registers
    vbroadcastsd ymm0, xmm0   # ymm0 = alpha (all lanes)
    vbroadcastsd ymm1, xmm1   # ymm1 = beta (all lanes)

    # xmm2-ymm2 will hold x values during inner loop

    xor r10, r10          # i = 0

.Lrow_loop:
    cmp r10, r12
    jge .Ldone

    # Compute row pointers for A and B
    mov rax, r10
    imul rax, r12          # i*n
    lea rcx, [r13 + rax*8] # A + i*n*8  (for row i)
    lea rdx, [r14 + rax*8] # B + i*n*8

    # Initialize accumulators for tmp and y
    vxorpd ymm2, ymm2, ymm2   # sum_tmp = 0
    vxorpd ymm3, ymm3, ymm3   # sum_y   = 0

    xor r11, r11              # j = 0

.Linner_loop:
    cmp r11, r12
    jge .Lend_inner

    # Load x[j] (up to 4 doubles) broadcast? No – we need one at a time unless we unroll.
    # We'll do scalar for simplicity, but use AVX for the multiply-add.
    movsd xmm4, [r8 + r11*8]  # x[j]
    vbroadcastsd ymm4, xmm4   # ymm4 = x[j] in all lanes

    # For A row: load 4 consecutive elements (if possible), else scalar.
    # Here we do simple scalar: load A[i][j] into xmm5
    movsd xmm5, [rcx + r11*8] # A[i][j]
    vbroadcastsd ymm5, xmm5   # ymm5 = A[i][j]

    vmulpd ymm6, ymm4, ymm5   # tmp_sum += A[i][j] * x[j] (but we're scalar, so just add)
    vaddpd ymm2, ymm2, ymm6

    # For B row
    movsd xmm7, [rdx + r11*8] # B[i][j]
    vbroadcastsd ymm7, xmm7
    vmulpd ymm8, ymm4, ymm7
    vaddpd ymm3, ymm3, ymm8

    inc r11
    jmp .Linner_loop

.Lend_inner:
    # Now reduce ymm2 and ymm3 to scalar
    vhaddpd ymm2, ymm2, ymm2   # horizontal add: [sum1,sum2,sum3,sum4] -> [sum1+sum2, sum3+sum4, ...]
    vhaddpd ymm2, ymm2, ymm2   # repeat
    vmovsd xmm2, xmm2          # get lower 64 bits (scalar sum_tmp)

    vhaddpd ymm3, ymm3, ymm3
    vhaddpd ymm3, ymm3, ymm3
    vmovsd xmm3, xmm3          # scalar sum_y

    # tmp[i] = sum_tmp
    movsd [r15 + r10*8], xmm2

    # y[i] = alpha * tmp[i] + beta * sum_y
    vmovsd xmm4, [r15 + r10*8]
    vmulsd xmm5, xmm4, xmm0    # alpha * tmp[i]
    vmulsd xmm6, xmm3, xmm1    # beta * sum_y
    vaddsd xmm7, xmm5, xmm6    # result
    movsd [r9 + r10*8], xmm7

    inc r10
    jmp .Lrow_loop

.Ldone:
    add rsp, 8
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    ret
    .size gesummv, .-gesummv
