# gesummv: y = alpha * (A * x) + beta * (B * x)
#
# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Register use on entry (System V AMD64):
#   rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
#   rcx = tmp, r8 = x, r9 = y
#
# For each row i, compute the dot products A[i,:]·x and B[i,:]·x in one
# pass over j, store the A-product in tmp[i], and write
# y[i] = alpha*tmp[i] + beta*(B[i,:]·x).

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    testq %rdi, %rdi
    jle .Lepilogue

    movq %rsi, %r12             # r12 = A
    movq %rdx, %r13             # r13 = B
    movq %rcx, %r14             # r14 = tmp
    movq %r8,  %r15             # r15 = x
    movq %r9,  %rbx             # rbx = y

    xorl %r10d, %r10d           # r10 = i
    xorl %r11d, %r11d           # r11 = i*n (element offset of row i)

.Lrow:
    leaq (%r12,%r11,8), %rsi    # rsi = &A[i*n]
    leaq (%r13,%r11,8), %rdx    # rdx = &B[i*n]
    xorpd %xmm4, %xmm4          # xmm4 = sum_j A[i][j]*x[j]
    xorpd %xmm5, %xmm5          # xmm5 = sum_j B[i][j]*x[j]
    xorl %ecx, %ecx             # rcx = j

.Lcol:
    cmpq %rdi, %rcx
    jge .Lcol_done
    movsd (%r15,%rcx,8), %xmm6  # x[j]

    movsd (%rsi,%rcx,8), %xmm7  # A[i][j]
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm4

    movsd (%rdx,%rcx,8), %xmm7  # B[i][j]
    mulsd %xmm6, %xmm7
    addsd %xmm7, %xmm5

    incq %rcx
    jmp .Lcol

.Lcol_done:
    movsd %xmm4, (%r14,%r10,8)  # tmp[i] = (A·x)[i]

    mulsd %xmm0, %xmm4          # alpha * (A·x)[i]
    mulsd %xmm1, %xmm5          # beta  * (B·x)[i]
    addsd %xmm5, %xmm4
    movsd %xmm4, (%rbx,%r10,8)  # y[i]

    addq %rdi, %r11             # next row offset += n
    incq %r10
    cmpq %rdi, %r10
    jl .Lrow

.Lepilogue:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size gesummv, .-gesummv

    .section .note.GNU-stack,"",@progbits
