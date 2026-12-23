# gesummv: y = alpha*A*x + beta*B*x, with tmp = A*x as scratch.
# Arguments (System V AMD64):
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp, r8 = x, r9 = y
#
# The additions are done in the same order as the C reference
# (sequential accumulation over j, no FMA), so results are bit-identical.

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq %r12
    pushq %r13
    pushq %r15

    testq %rdi, %rdi
    jle   .Ldone

    movq  %rdi, %r10          # r10 = n
    movq  %rsi, %r12          # r12 = pointer to current row of A
    movq  %rdx, %r13          # r13 = pointer to current row of B
    movq  %rdi, %r15
    shlq  $3, %r15            # r15 = row stride in bytes (n*8)
    xorq  %r11, %r11          # r11 = i

.Louter:
    xorpd %xmm2, %xmm2        # xmm2 = tmp accumulator (A*x sum)
    xorpd %xmm3, %xmm3        # xmm3 = y accumulator   (B*x sum)
    xorq  %rax, %rax          # rax = j

.Linner:
    movsd (%r8,%rax,8), %xmm4     # xmm4 = x[j]

    movsd (%r12,%rax,8), %xmm5    # xmm5 = A[i][j]
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm2            # tmp += A[i][j]*x[j]

    movsd (%r13,%rax,8), %xmm6    # xmm6 = B[i][j]
    mulsd %xmm4, %xmm6
    addsd %xmm6, %xmm3            # y += B[i][j]*x[j]

    incq  %rax
    cmpq  %r10, %rax
    jne   .Linner

    # tmp[i] = accumulated value (stored for the caller's scratch array)
    movsd %xmm2, (%rcx,%r11,8)

    # y[i] = alpha*tmp[i] + beta*y[i]
    mulsd %xmm0, %xmm2            # xmm2 = alpha*tmp
    mulsd %xmm1, %xmm3            # xmm3 = beta*y
    addsd %xmm3, %xmm2            # xmm2 = alpha*tmp + beta*y
    movsd %xmm2, (%r9,%r11,8)

    addq  %r15, %r12              # advance A row
    addq  %r15, %r13              # advance B row
    incq  %r11
    cmpq  %r10, %r11
    jne   .Louter

.Ldone:
    popq  %r15
    popq  %r13
    popq  %r12
    ret

    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
