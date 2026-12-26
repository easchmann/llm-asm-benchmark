.globl gesummv
.type gesummv, @function

gesummv:
    # rdi = n
    # xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

    movapd %xmm0, %xmm8        # keep alpha safe
    movapd %xmm1, %xmm9        # keep beta safe

    xor    %r10, %r10          # i = 0

.Louter:
    cmp    %rdi, %r10
    jge    .Ldone

    xorpd  %xmm2, %xmm2        # sum_a = 0
    xorpd  %xmm3, %xmm3        # sum_b = 0
    xor    %r11, %r11          # j = 0

.Linner:
    cmp    %rdi, %r11
    jge    .Linner_done

    movsd  (%rsi, %r11, 8), %xmm4   # A[i*n+j]
    movsd  (%rdx, %r11, 8), %xmm5   # B[i*n+j]
    movsd  (%r8,  %r11, 8), %xmm6   # x[j]

    mulsd  %xmm6, %xmm4
    addsd  %xmm4, %xmm2             # sum_a += A[i*n+j]*x[j]

    mulsd  %xmm6, %xmm5
    addsd  %xmm5, %xmm3             # sum_b += B[i*n+j]*x[j]

    inc    %r11
    jmp    .Linner

.Linner_done:
    movsd  %xmm2, (%rcx, %r10, 8)   # tmp[i] = sum_a

    movapd %xmm8, %xmm7
    mulsd  %xmm2, %xmm7             # alpha*sum_a
    movapd %xmm9, %xmm10
    mulsd  %xmm3, %xmm10            # beta*sum_b
    addsd  %xmm10, %xmm7
    movsd  %xmm7, (%r9, %r10, 8)    # y[i] = alpha*sum_a + beta*sum_b

    lea    (%rsi, %rdi, 8), %rsi    # advance A row pointer by n doubles
    lea    (%rdx, %rdi, 8), %rdx    # advance B row pointer by n doubles

    inc    %r10
    jmp    .Louter

.Ldone:
    ret

.size gesummv, .-gesummv
