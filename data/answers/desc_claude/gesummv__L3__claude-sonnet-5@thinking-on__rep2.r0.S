# gesummv: y = alpha*A*x + beta*B*x
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV x86-64 calling convention:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = B
#   rcx = tmp
#   r8  = x
#   r9  = y

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    push %rbx
    push %r12
    push %r13

    movq %rdi, %r10        # r10 = n (loop bound)
    movq %r10, %rbx
    shlq $3, %rbx           # rbx = n*8 = row stride in bytes

    movq %rsi, %r12         # r12 = pointer to current row of A
    movq %rdx, %r13         # r13 = pointer to current row of B

    xorq %r11, %r11         # r11 = i = 0

.Louter:
    cmpq %r10, %r11
    jge .Ldone

    xorpd %xmm2, %xmm2      # sum_a = 0
    xorpd %xmm3, %xmm3      # sum_b = 0
    xorq %rax, %rax         # j = 0

.Linner:
    cmpq %r10, %rax
    jge .Linner_done

    movsd (%r12,%rax,8), %xmm4
    mulsd (%r8,%rax,8), %xmm4
    addsd %xmm4, %xmm2

    movsd (%r13,%rax,8), %xmm5
    mulsd (%r8,%rax,8), %xmm5
    addsd %xmm5, %xmm3

    incq %rax
    jmp .Linner

.Linner_done:
    movsd %xmm2, (%rcx,%r11,8)   # tmp[i] = sum_a (scratch, not checked)

    mulsd %xmm0, %xmm2           # alpha * sum_a
    mulsd %xmm1, %xmm3           # beta  * sum_b
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r9,%r11,8)    # y[i] = alpha*sum_a + beta*sum_b

    addq %rbx, %r12              # advance to next row of A
    addq %rbx, %r13              # advance to next row of B
    incq %r11
    jmp .Louter

.Ldone:
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size gesummv, .-gesummv
