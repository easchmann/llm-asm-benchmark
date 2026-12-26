.globl gesummv
.type gesummv, @function
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y

    push %r12
    push %r13

    xorq %r10, %r10          # i = 0

.Lrow_loop:
    cmpq %rdi, %r10
    jge .Lrow_done

    movq %r10, %rax
    imulq %rdi, %rax         # rax = i * n
    leaq (%rsi,%rax,8), %r12 # pointer to A row i
    leaq (%rdx,%rax,8), %r13 # pointer to B row i

    xorpd %xmm2, %xmm2       # sum_a = 0
    xorpd %xmm3, %xmm3       # sum_b = 0

    xorq %r11, %r11          # j = 0

.Lcol_loop:
    cmpq %rdi, %r11
    jge .Lcol_done

    movsd (%r8,%r11,8), %xmm5      # x[j]

    movsd (%r12,%r11,8), %xmm4     # A[i][j]
    mulsd %xmm5, %xmm4
    addsd %xmm4, %xmm2

    movsd (%r13,%r11,8), %xmm6     # B[i][j]
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm3

    incq %r11
    jmp .Lcol_loop

.Lcol_done:
    movsd %xmm2, (%rcx,%r10,8)     # tmp[i] = sum_a

    mulsd %xmm0, %xmm2             # alpha * sum_a
    mulsd %xmm1, %xmm3             # beta  * sum_b
    addsd %xmm3, %xmm2

    movsd %xmm2, (%r9,%r10,8)      # y[i]

    incq %r10
    jmp .Lrow_loop

.Lrow_done:
    pop %r13
    pop %r12
    ret
