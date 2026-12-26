    .text
    .globl scal
    .type scal, @function

scal:
    # void scal(long n, double a, double *x)
    # System V calling convention:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x

    movq    %rdi, %rcx        # rcx = n (loop counter)
    testq   %rcx, %rcx
    jle     .Ldone            # if n <= 0, done (though n >= 1 per spec)

    # We will use AVX (256-bit) to process 4 doubles at a time.
    # a is in %xmm0. We need to broadcast it to a YMM register.

    # Broadcast a from xmm0 to ymm1
    vmovddup %xmm0, %ymm1     # ymm1 = [a, a, a, a]

.Lloop:
    # Process 4 doubles at a time if we have at least 4 left
    cmpq    $4, %rcx
    jl      .Lsmall

.Lmain:
    vmulpd  (%rsi), %ymm1, %ymm0
    vmovapd %ymm0, (%rsi)
    addq    $32, %rsi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lmain
    jmp     .Lsmall

.Lsmall:
    # Handle remaining 1-3 elements
    testq   %rcx, %rcx
    jle     .Ldone

.Lrem:
    vmulpd  (%rsi), %xmm0, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jg      .Lrem

.Ldone:
    ret
    .size scal, .-scal
