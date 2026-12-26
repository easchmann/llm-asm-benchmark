    .text
    .globl scal
    .type scal, @function

scal:
    # void scal(long n, double a, double *x)
    # System V calling convention:
    #   %rdi = n
    #   %xmm0 = a
    #   %rsi = x

    # Save n
    movq    %rdi, %rcx        # rcx = n (loop counter)
    testq   %rcx, %rcx
    jle     .Ldone            # if n <= 0, done (though n >= 1 per spec)

    # Broadcast a from xmm0 to ymm1 using vmovddup + vinsertf128
    vmovddup %xmm0, %xmm1     # xmm1 = [a, a]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  # ymm1 = [a, a, a, a]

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

    # Process 2 doubles at a time if we have at least 2 left
    cmpq    $2, %rcx
    jl      .Lrem1

.Lrem2:
    vmulpd  (%rsi), %xmm1, %xmm0
    vmovapd %xmm0, (%rsi)
    addq    $16, %rsi
    subq    $2, %rcx
    cmpq    $2, %rcx
    jge     .Lrem2

    # If rcx == 1, process one more element
    testq   %rcx, %rcx
    je      .Ldone

.Lrem1:
    vmulpd  (%rsi), %xmm1, %xmm0
    movsd   %xmm0, (%rsi)
    addq    $8, %rsi
    subq    $1, %rcx

.Ldone:
    ret
    .size scal, .-scal
