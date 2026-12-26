# x86-64 Linux, AT&T syntax
# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
#
# System V AMD64 ABI argument mapping:
#   %rdi  = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rdx  = A
#   %rcx  = B
#   %r8   = tmp
#   %r9   = x
#   8th arg y is on stack at [%rsp+8] on entry

.text
.globl gesummv
.type gesummv, @function

gesummv:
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

    # After 8 pushes (64 bytes) + sub 16 = 80 bytes from original rsp
    # y was at original_rsp + 8, so now at [%rsp + 80 + 8] = [%rsp + 88]
    movq    88(%rsp), %r15    # r15 = y

    # Save key values in callee-saved registers
    movq    %rdi, %r10        # r10 = n
    movq    %rdx, %r11        # r11 = A
    movq    %rcx, %r12        # r12 = B
    movq    %r8,  %r13        # r13 = tmp
    movq    %r9,  %r14        # r14 = x
    # r15 = y (saved above)
    # rbx will be used as loop counter

    # Save alpha and beta in the 16 bytes we allocated
    movsd   %xmm0, 0(%rsp)    # [rsp+0] = alpha
    movsd   %xmm1, 8(%rsp)    # [rsp+8] = beta

    # If n == 0, return early (problem says n >= 1, but safe check)
    cmpq    $0, %r10
    je      .Ldone

    # Phase 1: Compute tmp = A * x
    # For i = 0 to n-1:
    #   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    xorq    %rbx, %rbx        # rbx = i

.Louter_A:
    # Compute base pointer for row i of A: A + i*n*8
    movq    %r10, %rcx
    imulq   %rbx, %rcx        # rcx = i * n
    leaq    (%r11, %rcx, 8), %r8   # r8 = &A[i*n]  (uses scale 8)

    # Dot product of A[i*n..i*n+n-1] with x[0..n-1]
    movq    %r14, %rdx        # rdx = &x[0]
    movq    %r10, %rcx        # rcx = n (inner loop count)
    xorpd   %xmm0, %xmm0      # accumulator

.Linner_A:
    movsd   (%r8), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    $8, %rdx
    decq    %rcx
    jne     .Linner_A

    # Store tmp[i] = xmm0
    # tmp + i*8
    leaq    (%r13, %rbx, 8), %rdx
    movsd   %xmm0, (%rdx)

    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Louter_A

    # Phase 2: For each i, compute y[i] = alpha * tmp[i] + beta * (B row i dot x)
    xorq    %rbx, %rbx        # rbx = i

.Louter_B:
    # Compute base pointer for row i of B: B + i*n*8
    movq    %r10, %rcx
    imulq   %rbx, %rcx        # rcx = i * n
    leaq    (%r12, %rcx, 8), %r8   # r8 = &B[i*n]

    # Dot product of B[i*n..i*n+n-1] with x[0..n-1]
    movq    %r14, %rdx        # rdx = &x[0]
    movq    %r10, %rcx        # rcx = n
    xorpd   %xmm0, %xmm0      # accumulator for B row dot x

.Linner_B:
    movsd   (%r8), %xmm1
    mulsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r8
    addq    $8, %rdx
    decq    %rcx
    jne     .Linner_B

    # Now compute y[i] = alpha * tmp[i] + beta * (B row i dot x)
    # Load alpha, beta, tmp[i]
    movsd   0(%rsp), %xmm1    # alpha
    movsd   8(%rsp), %xmm3    # beta
    leaq    (%r13, %rbx, 8), %rdx
    movsd   (%rdx), %xmm2     # xmm2 = tmp[i]

    # y[i] = alpha * tmp[i] + beta * (B*x)_i
    mulsd   %xmm1, %xmm2      # xmm2 = alpha * tmp[i]
    mulsd   %xmm3, %xmm0      # xmm0 = beta * (B*x)_i
    addsd   %xmm0, %xmm2      # xmm2 = alpha*tmp[i] + beta*(B*x)_i

    # Store y[i]
    leaq    (%r15, %rbx, 8), %rdx
    movsd   %xmm2, (%rdx)

    incq    %rbx
    cmpq    %r10, %rbx
    jl      .Louter_B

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
