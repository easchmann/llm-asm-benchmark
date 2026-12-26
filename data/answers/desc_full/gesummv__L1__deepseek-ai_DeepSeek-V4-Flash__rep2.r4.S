    .text
    .globl gesummv
    .type gesummv, @function

# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# System V: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=B, rcx=tmp, r8=x, r9=y

gesummv:
    # Save callee-saved registers we'll use
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # No need to align because we use movups (unaligned)

    # Copy alpha and beta to callee-saved FPU? Not possible; they are in xmm0/xmm1.
    # We'll just keep them in xmm registers since they are preserved across our own code (no calls).
    # But to be safe against compiler optimizations, we can move them to memory on stack.
    # Allocate space for two doubles on stack.
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)   # alpha
    movsd   %xmm1, 8(%rsp)   # beta

    movq    %rdi, %r11       # n
    xorl    %r10d, %r10d     # i = 0

.row_loop:
    # Compute row offset: i * n * 8
    movq    %r10, %rax
    imulq   %r11, %rax
    leaq    (%rsi,%rax,8), %r12   # &A[i][0]
    leaq    (%rdx,%rax,8), %r13   # &B[i][0]

    # Initialize accumulators
    xorpd   %xmm0, %xmm0     # sum_A
    xorpd   %xmm1, %xmm1     # sum_B

    # Process main 2-element chunks (SSE2 has packed double in 128-bit)
    movq    %r11, %r14
    andq    $-2, %r14        # n2 = n - (n%2)
    xorl    %ebx, %ebx       # j = 0

    cmpq    $2, %r11
    jl      .tail_loop

.chunk_loop:
    cmpq    %r14, %rbx
    jge     .end_chunks

    # Load 2 elements from each
    movupd  (%r12,%rbx,8), %xmm2  # A[i][j..j+1]
    movupd  (%r13,%rbx,8), %xmm3  # B[i][j..j+1]
    movupd  (%r8,%rbx,8), %xmm4   # x[j..j+1]

    mulpd   %xmm4, %xmm2      # A*x
    mulpd   %xmm4, %xmm3      # B*x
    addpd   %xmm2, %xmm0
    addpd   %xmm3, %xmm1

    addq    $2, %rbx
    jmp     .chunk_loop

.end_chunks:
    # Reduce sum_A (xmm0) to scalar
    movapd  %xmm0, %xmm2
    unpckhpd %xmm2, %xmm2    # xmm2[1] = xmm0[1]
    addsd   %xmm2, %xmm0     # xmm0 = xmm0[0] + xmm0[1]

    # Reduce sum_B (xmm1) to scalar
    movapd  %xmm1, %xmm2
    unpckhpd %xmm2, %xmm2
    addsd   %xmm2, %xmm1

    # Tail (n % 2) – at most 1 element
    movq    %r11, %r15
    andq    $1, %r15
    jz      .have_sums

.tail_loop:
    movsd   (%r12,%rbx,8), %xmm2  # A[i][j]
    movsd   (%r13,%rbx,8), %xmm3  # B[i][j]
    movsd   (%r8,%rbx,8), %xmm4   # x[j]

    mulsd   %xmm4, %xmm2
    mulsd   %xmm4, %xmm3
    addsd   %xmm2, %xmm0
    addsd   %xmm3, %xmm1

.have_sums:
    # Store tmp[i] = sum_A
    movsd   %xmm0, (%rcx,%r10,8)

    # Load alpha and beta from stack
    movsd   0(%rsp), %xmm14  # alpha
    movsd   8(%rsp), %xmm15  # beta

    # y[i] = alpha * tmp + beta * sum_B
    mulsd   %xmm14, %xmm0
    mulsd   %xmm15, %xmm1
    addsd   %xmm0, %xmm1      # result in xmm1? lets put in xmm0
    movapd  %xmm1, %xmm0

    movsd   %xmm0, (%r9,%r10,8)

    incq    %r10
    cmpq    %r11, %r10
    jl      .row_loop

    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
