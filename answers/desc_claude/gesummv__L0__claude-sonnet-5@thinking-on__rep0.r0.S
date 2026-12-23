.globl gesummv
.text
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y
    push %rbx
    push %r12
    push %r13

    # stride = n * 8 bytes (size of one row of A or B)
    mov %rdi, %rax
    shl $3, %rax
    mov %rax, %rbx          # rbx = row stride in bytes

    mov %rsi, %r10          # r10 = current row pointer into A
    mov %rdx, %r11          # r11 = current row pointer into B
    xor %r13, %r13          # r13 = i = 0

.Louter:
    cmp %r13, %rdi           # compute rdi - r13
    jle .Lend                # if n <= i, done

    xorpd %xmm2, %xmm2       # tmp_i accumulator
    xorpd %xmm3, %xmm3       # y_i accumulator
    xor %r12, %r12           # j = 0

.Linner:
    cmp %r12, %rdi            # compute rdi - r12
    jle .Linner_done          # if n <= j, inner loop done

    movsd (%r10,%r12,8), %xmm4    # A[i*n+j]
    movsd (%r8,%r12,8), %xmm5     # x[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2

    movsd (%r11,%r12,8), %xmm6    # B[i*n+j]
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3

    inc %r12
    jmp .Linner

.Linner_done:
    mulsd %xmm0, %xmm2        # xmm2 = alpha * tmp_i
    mulsd %xmm1, %xmm3        # xmm3 = beta * y_i
    addsd %xmm3, %xmm2        # xmm2 = alpha*tmp_i + beta*y_i
    movsd %xmm2, (%r9,%r13,8) # y[i] = result

    add %rbx, %r10            # advance A row pointer
    add %rbx, %r11            # advance B row pointer
    inc %r13
    jmp .Louter

.Lend:
    pop %r13
    pop %r12
    pop %rbx
    ret
