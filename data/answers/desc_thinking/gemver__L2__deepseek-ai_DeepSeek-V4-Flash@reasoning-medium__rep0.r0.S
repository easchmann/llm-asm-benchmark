# gemver implementation in x86-64 assembly (AT&T syntax)
# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x,
#             const double *y, const double *z)

.text
.globl gemver
.type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Save alpha and beta (passed in xmm0, xmm1)
    movsd   %xmm0, (%rsp)
    movsd   %xmm1, 8(%rsp)

    # Save n in rbp
    movq    %rdi, %rbp

    # Load stack arguments into registers
    movq    88(%rsp), %r12   # u2
    movq    96(%rsp), %r13   # v2
    movq    104(%rsp), %r14  # w
    movq    112(%rsp), %r15  # x
    movq    120(%rsp), %r10  # y
    movq    128(%rsp), %r11  # z

    # Step 1: A = A + u1 v1^T + u2 v2^T
    xorl    %ebx, %ebx          # i = 0
    testq   %rbp, %rbp
    jle     .Lstep2

.Louter1:
    # row offset = i*n
    movq    %rbx, %rax
    imulq   %rbp, %rax
    leaq    (%rcx,%rax,8), %rsi   # rsi = A + i*n (double*)

    # load u1[i], u2[i]
    movsd   (%r8,%rbx,8), %xmm2
    movsd   (%r12,%rbx,8), %xmm3

    xorl    %edx, %edx           # j = 0

.Linner1:
    # contribution = u1[i]*v1[j] + u2[i]*v2[j]
    movsd   (%r9,%rdx,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r13,%rdx,8), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4

    # A[i*n+j] += contribution
    movsd   (%rsi,%rdx,8), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rsi,%rdx,8)

    incq    %rdx
    cmpq    %rbp, %rdx
    jl      .Linner1

    incq    %rbx
    cmpq    %rbp, %rbx
    jl      .Louter1

.Lstep2:
    # Step 2: x = x + beta * A^T * y + z
    movsd   8(%rsp), %xmm1       # beta
    xorl    %ebx, %ebx           # i = 0
    testq   %rbp, %rbp
    jle     .Lstep3

.Louter2:
    xorpd   %xmm7, %xmm7         # sum = 0
    xorl    %edx, %edx           # j = 0

.Linner2:
    # A[j*n + i]
    movq    %rdx, %rax
    imulq   %rbp, %rax
    addq    %rbx, %rax
    movsd   (%rcx,%rax,8), %xmm6
    mulsd   (%r10,%rdx,8), %xmm6 # * y[j]
    addsd   %xmm6, %xmm7

    incq    %rdx
    cmpq    %rbp, %rdx
    jl      .Linner2

    # x[i] = x[i] + beta*sum + z[i]
    movsd   (%r15,%rbx,8), %xmm6
    mulsd   %xmm1, %xmm7         # beta * sum
    addsd   %xmm7, %xmm6
    addsd   (%r11,%rbx,8), %xmm6 # + z[i]
    movsd   %xmm6, (%r15,%rbx,8)

    incq    %rbx
    cmpq    %rbp, %rbx
    jl      .Louter2

.Lstep3:
    # Step 3: w = w + alpha * A * x
    movsd   (%rsp), %xmm0        # alpha
    xorl    %ebx, %ebx           # i = 0
    testq   %rbp, %rbp
    jle     .Ldone

.Louter3:
    xorpd   %xmm7, %xmm7         # sum = 0
    movq    %rbx, %rax
    imulq   %rbp, %rax
    leaq    (%rcx,%rax,8), %rsi  # rsi = A + i*n

    xorl    %edx, %edx           # j = 0

.Linner3:
    movsd   (%rsi,%rdx,8), %xmm6
    mulsd   (%r15,%rdx,8), %xmm6 # * x[j]
    addsd   %xmm6, %xmm7

    incq    %rdx
    cmpq    %rbp, %rdx
    jl      .Linner3

    # w[i] = w[i] + alpha*sum
    movsd   (%r14,%rbx,8), %xmm6
    mulsd   %xmm0, %xmm7
    addsd   %xmm7, %xmm6
    movsd   %xmm6, (%r14,%rbx,8)

    incq    %rbx
    cmpq    %rbp, %rbx
    jl      .Louter3

.Ldone:
    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
