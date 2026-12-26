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
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp

    # Save n, alpha, beta to stack
    movq    %rdi, -16(%rbp)          # n
    movsd   %xmm0, -24(%rbp)         # alpha
    movsd   %xmm1, -32(%rbp)         # beta

    # Save pointers in registers
    movq    %rsi, %r12               # A
    movq    %rdx, %r13               # B
    movq    %rcx, %r14               # tmp
    movq    %r8,  %r15               # x
    movq    %r9,  %rbx               # y

    # rax = n (for comparison and index computation)
    movq    %rdi, %rax

    # rcx = i (outer loop index)
    movq    $0, %rcx

.Louter_loop:
    # if (i >= n) goto .Ldone
    cmpq    %rax, %rcx
    jge     .Ldone

    # Compute i*n
    movq    %rcx, %r10
    imulq   %rax, %r10               # r10 = i * n

    # Row start pointers
    leaq    (%r12, %r10, 8), %r10    # r10 = &A[i*n]
    leaq    (%r13, %r10, 8), %r11    # r11 = &B[i*n]

    # Pointers to tmp[i] and y[i]
    leaq    (%r14, %rcx, 8), %rdi    # rdi = &tmp[i]
    leaq    (%rbx, %rcx, 8), %rdx    # rdx = &y[i]

    # Zero initializers
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%rdi)            # tmp[i] = 0.0
    movsd   %xmm0, (%rdx)            # y[i] = 0.0

    # Accumulators
    xorpd   %xmm2, %xmm2             # xmm2 = tmp_acc
    xorpd   %xmm3, %xmm3             # xmm3 = y_acc

    # Inner loop: j from 0 to n-1
    movq    $0, %rsi                 # rsi = j

.Linner_loop:
    cmpq    %rax, %rsi
    jge     .Linner_done

    # A[i*n + j] is at r10 + j*8
    # B[i*n + j] is at r11 + j*8
    # x[j] is at r15 + j*8

    # Load A[i*n+j]
    leaq    (%r10, %rsi, 8), %r8     # r8 = &A[i*n+j]
    movsd   (%r8), %xmm4

    # Load x[j]
    leaq    (%r15, %rsi, 8), %r9     # r9 = &x[j]
    movsd   (%r9), %xmm5

    # tmp_acc += A[i*n+j] * x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm2

    # Load B[i*n+j]
    leaq    (%r11, %rsi, 8), %r8     # r8 = &B[i*n+j]
    movsd   (%r8), %xmm4

    # y_acc += B[i*n+j] * x[j]
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm3

    # j++
    incq    %rsi
    jmp     .Linner_loop

.Linner_done:
    # Store tmp[i] = tmp_acc
    leaq    (%r14, %rcx, 8), %rdi
    movsd   %xmm2, (%rdi)

    # Load alpha and beta
    movsd   -24(%rbp), %xmm4         # alpha
    movsd   -32(%rbp), %xmm5         # beta

    # y[i] = alpha * tmp_acc + beta * y_acc
    mulsd   %xmm2, %xmm4             # alpha * tmp_acc
    mulsd   %xmm3, %xmm5             # beta * y_acc
    addsd   %xmm5, %xmm4             # sum

    leaq    (%rbx, %rcx, 8), %rdi
    movsd   %xmm4, (%rdi)

    # i++
    incq    %rcx
    jmp     .Louter_loop

.Ldone:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
