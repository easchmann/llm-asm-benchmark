# dot.S - dot product using AVX
    .text
    .globl dot
    .type dot, @function
dot:
    # Prologue not needed (leaf function, no callee-saved used)

    # rdi = n, rsi = x, rdx = y
    # Compute vector loop limit: n & ~3
    movq    %rdi, %rax
    andq    $-4, %rax               # rax = n - (n % 4)

    # Initialize accumulator to zero (ymm0)
    vxorps  %ymm0, %ymm0, %ymm0

    # Vector loop (i = 0; i < rax; i += 4)
    xorl    %ecx, %ecx              # i = 0
.Lvector_loop:
    cmpq    %rax, %rcx
    jge     .Lvector_done
    # Load x[i..i+3] and y[i..i+3]
    vmovupd (%rsi,%rcx,8), %ymm1    # x[i..i+3]
    vmulpd  (%rdx,%rcx,8), %ymm1, %ymm1  # x[i..i+3] * y[i..i+3]
    vaddpd  %ymm1, %ymm0, %ymm0     # accumulate
    addq    $4, %rcx
    jmp     .Lvector_loop
.Lvector_done:

    # Reduce ymm0: sum four doubles into xmm0
    vextractf128 $1, %ymm0, %xmm1   # high 128 bits -> xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # low = low + high
    vunpckhpd %xmm0, %xmm0, %xmm1   # xmm1 = [high lane]
    vaddsd  %xmm1, %xmm0, %xmm0     # xmm0 = sum of low two lanes

    # Scalar remainder (i = rax; i < n; i++)
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   (%rdx,%rcx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    jmp     .Lscalar_loop
.Ldone:
    # Clear upper parts of YMM registers to avoid SSE/AVX transition penalty
    vzeroupper
    ret

    .size dot, .-dot
