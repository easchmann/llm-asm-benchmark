    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp

    # Save registers that will be used
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    # Arguments:
    #   rdi = n (long)
    #   rsi = x (const double*)

    # Initialize sum to 0.0
    xorpd   %xmm0, %xmm0

    # Check if n is small (we'll handle 4 at a time with SSE, and unroll)
    movq    %rdi, %rcx
    testq   %rcx, %rcx
    jle     .Lreturn

    # Vectorized loop handling 4 doubles at a time
    movq    %rcx, %rax
    shrq    $2, %rax           # rax = n / 4
    shlq    $2, %rax           # rax = (n/4)*4
    jz      .Lscalar_init      # if n < 4, go scalar

    # Process main vectorized part (n/4 iterations)
    xorl    %r8d, %r8d         # i = 0
    xorpd   %xmm1, %xmm1       # vector accumulator

.Lvec_loop:
    movupd  (%rsi,%r8,8), %xmm2    # load 2 doubles
    movupd  16(%rsi,%r8,8), %xmm3   # load next 2 doubles
    mulpd   %xmm2, %xmm2
    mulpd   %xmm3, %xmm3
    addpd   %xmm2, %xmm1
    addpd   %xmm3, %xmm1
    addq    $4, %r8
    cmpq    %rax, %r8
    jl      .Lvec_loop

    # Horizontal add from vector to scalar
    movapd  %xmm1, %xmm2
    unpckhpd %xmm1, %xmm2
    addsd   %xmm2, %xmm1        # sum of both halves

    # Handle remaining elements (n % 4)
    movq    %rcx, %rdx
    andq    $3, %rdx            # remainder = n % 4
    jz      .Ldone

    # Scalar loop for the rest
    movq    %rax, %r9           # start index = (n/4)*4
    jmp     .Lscalar_loop

.Lscalar_init:
    # For n < 4, start from index 0
    xorl    %r9d, %r9d
    movq    %rcx, %rdx          # rdx = n
    xorpd   %xmm1, %xmm1        # scalar accumulator

.Lscalar_loop:
    movsd   (%rsi,%r9,8), %xmm2
    mulsd   %xmm2, %xmm2
    addsd   %xmm2, %xmm1
    incq    %r9
    decq    %rdx
    jnz     .Lscalar_loop

    jmp     .Ldone

.Lreturn:
    # n <= 0, return 0.0
    xorpd   %xmm0, %xmm0
    jmp     .Lepilogue

.Ldone:
    # xmm1 now contains the sum of squares
    movapd  %xmm1, %xmm0
    sqrtsd  %xmm0, %xmm0

.Lepilogue:
    # Epilogue
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size nrm2, .-nrm2
