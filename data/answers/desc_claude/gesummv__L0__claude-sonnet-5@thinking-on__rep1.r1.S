.globl gesummv
.text
gesummv:
    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp   (unused, scratch not required to be written)
    # r8  = x
    # r9  = y

    pushq %r14
    pushq %r15

    leaq (,%rdi,8), %r15      # r15 = n * 8 (bytes per row)
    xorq %r10, %r10           # i = 0

.Louter:
    cmpq %rdi, %r10
    jge  .Lend

    xorpd %xmm2, %xmm2        # tmp_acc = 0.0
    xorpd %xmm3, %xmm3        # y_acc   = 0.0
    xorq  %r14, %r14          # j = 0

.Linner:
    cmpq %rdi, %r14
    jge  .Linner_done

    movsd (%rsi,%r14,8), %xmm4   # A[i*n+j]
    movsd (%r8,%r14,8), %xmm5    # x[j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2           # tmp_acc += A[i*n+j]*x[j]

    movsd (%rdx,%r14,8), %xmm6   # B[i*n+j]
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3           # y_acc += B[i*n+j]*x[j]

    incq %r14
    jmp  .Linner

.Linner_done:
    mulsd %xmm0, %xmm2        # alpha * tmp_acc
    mulsd %xmm1, %xmm3        # beta  * y_acc
    addsd %xmm3, %xmm2        # y[i] = alpha*tmp_acc + beta*y_acc
    movsd %xmm2, (%r9)

    addq $8, %r9               # advance y pointer
    addq %r15, %rsi            # advance A row pointer
    addq %r15, %rdx            # advance B row pointer

    incq %r10
    jmp  .Louter

.Lend:
    popq %r15
    popq %r14
    ret
