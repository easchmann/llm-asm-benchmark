.globl nrm2
.type nrm2, @function

nrm2:
    # n >= 1 guaranteed by the caller
    # rdi = n, rsi = x

    cmpq    $8, %rdi
    jl      .Lsmall

    # AVX2 path: process 4 doubles (YMM) at a time
    vxorpd  %ymm0, %ymm0, %ymm0        # accumulator = 0.0

    # Compute number of full 4-element chunks
    movq    %rdi, %r8
    shrq    $2, %r8                    # r8 = n / 4
    # r8 * 32 = number of bytes to process in chunks
    leaq    (%rsi,%r8,8), %rax         # pointer to end of chunk area (n/4 * 8 bytes)
    leaq    (%rax,%rax,4), %rax        # multiply by 5 to get *40? No, just use shl
    # Actually, better: r8 * 32 can be done as:
    movq    %r8, %rcx
    shlq    $5, %rcx                   # rcx = r8 * 32
    addq    %rcx, %rsi                 # rsi now points to end of chunk loop
    movq    %rsi, %rax                 # keep end pointer in rax
    subq    %rcx, %rsi                 # restore rsi to start

.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    cmpq    %rax, %rsi
    jne     .Lloop4

    # Horizontal reduction: sum the four doubles in ymm0 into xmm0
    vhaddpd  %ymm0, %ymm0, %ymm0       # ymm0 = [a+b, a+b, c+d, c+d]
    vperm2f128 $1, %ymm0, %ymm0, %ymm1 # ymm1 = high lane of ymm0
    vaddpd   %ymm1, %ymm0, %ymm0       # ymm0 = [a+b+c+d, ...]
    # The sum is now in the low double of xmm0

    # Handle remainder (0..3 elements)
    movq    %rdi, %rdx
    andq    $3, %rdx                   # rdx = n % 4
    testq   %rdx, %rdx
    jz      .Lsqrt                     # no remainder, go to sqrt

.Lremloop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lremloop

    jmp     .Lsqrt

.Lsmall:
    # Scalar loop for n < 8
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdi, %rdx
.Lsmallloop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rsi
    decq    %rdx
    jnz     .Lsmallloop

.Lsqrt:
    sqrtsd  %xmm0, %xmm0
    ret

.size nrm2, .-nrm2
