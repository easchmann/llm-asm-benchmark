    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    # void gesummv(long n, double alpha, double beta,
    #              const double *A, const double *B,
    #              double *tmp, const double *x, double *y)
    #
    # System V x86-64 calling convention:
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8  = x
    # %r9  = y

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Save arguments to stack
    movq    %rdi, -8(%rbp)       # n
    movsd   %xmm0, -16(%rbp)     # alpha
    movsd   %xmm1, -24(%rbp)     # beta

    # Save pointers in registers
    movq    %rsi, %r12           # A
    movq    %rdx, %r13           # B
    movq    %rcx, %r14           # tmp
    movq    %r8,  %r15           # x
    movq    %r9,  %rbx           # y

    # i = 0
    movq    $0, %r12            # reuse r12 as loop index i, but wait, A is in r12
    # Let me reorganize: use different registers
    # r12 = A, r13 = B, r14 = tmp, r15 = x, rbx = y
    # Need registers for i, j
    # Let's use rax and rcx for i and j, but we need to be careful

    # Actually, let me redo the register allocation:
    # r12 = A
    # r13 = B
    # r14 = tmp
    # r15 = x
    # rbx = y
    # We need two more general registers for i and j
    # We have rax, rcx, rdi available (rdi had n, but we saved it)

    movq    -8(%rbp), %rax      # rax = n
    movq    $0, %rcx             # rcx = i

.Louter_loop:
    # if (i >= n) goto done
    cmpq    %rax, %rcx
    jge     .Ldone

    # tmp[i] = 0.0
    # y[i] = 0.0
    # Pointer to tmp[i]: tmp + i*8
    leaq    (%r14, %rcx, 8), %rdi   # rdi = &tmp[i]
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdi)            # tmp[i] = 0.0

    # Pointer to y[i]: y + i*8
    leaq    (%rbx, %rcx, 8), %rdx    # rdx = &y[i]
    movsd   %xmm0, (%rdx)            # y[i] = 0.0

    # tmp_acc = 0.0, y_acc = 0.0
    xorpd   %xmm2, %xmm2            # xmm2 = tmp_acc
    xorpd   %xmm3, %xmm3            # xmm3 = y_acc

    # j = 0
    movq    $0, %rdi                 # rdi = j

.Linner_loop:
    # if (j >= n) goto inner_done
    cmpq    %rax, %rdi
    jge     .Linner_done

    # idx = i * n + j
    # We need to compute i*n + j
    # rax = n, rcx = i, rdi = j
    movq    %rcx, %rsi
    imulq   %rax, %rsi               # rsi = i * n
    addq    %rdi, %rsi               # rsi = i*n + j

    # Load A[i*n+j]
    leaq    (%r12, %rsi, 8), %r8     # r8 = &A[i*n+j]
    movsd   (%r8), %xmm4             # xmm4 = A[i*n+j]

    # Load x[j]
    leaq    (%r15, %rdi, 8), %r9     # r9 = &x[j]
    movsd   (%r9), %xmm5             # xmm5 = x[j]

    # tmp_acc += A[i*n+j] * x[j]
    mulsd   %xmm5, %xmm4             # xmm4 = A[i*n+j] * x[j]
    addsd   %xmm4, %xmm2             # xmm2 += xmm4

    # Load B[i*n+j]
    leaq    (%r13, %rsi, 8), %r8     # r8 = &B[i*n+j]
    movsd   (%r8), %xmm4             # xmm4 = B[i*n+j]

    # y_acc += B[i*n+j] * x[j]
    # xmm5 still has x[j]
    mulsd   %xmm5, %xmm4             # xmm4 = B[i*n+j] * x[j]
    addsd   %xmm4, %xmm3             # xmm3 += xmm4

    # j++
    incq    %rdi
    jmp     .Linner_loop

.Linner_done:
    # tmp[i] = tmp_acc (xmm2)
    leaq    (%r14, %rcx, 8), %rdi    # rdi = &tmp[i]
    movsd   %xmm2, (%rdi)

    # y[i] = alpha * tmp[i] + beta * y[i]
    # Load alpha and beta
    movsd   -16(%rbp), %xmm4         # xmm4 = alpha
    movsd   -24(%rbp), %xmm5         # xmm5 = beta

    # alpha * tmp_acc
    mulsd   %xmm2, %xmm4             # xmm4 = alpha * tmp_acc

    # beta * y_acc
    mulsd   %xmm3, %xmm5             # xmm5 = beta * y_acc

    # sum
    addsd   %xmm5, %xmm4             # xmm4 = alpha*tmp_acc + beta*y_acc

    # y[i] = result
    leaq    (%rbx, %rcx, 8), %rdi    # rdi = &y[i]
    movsd   %xmm4, (%rdi)

    # i++
    incq    %rcx
    jmp     .Louter_loop

.Ldone:
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
