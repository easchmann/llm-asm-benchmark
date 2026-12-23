    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    test    %rdi, %rdi
    jle     .Ldone

    # Broadcast a (lower 64-bit of xmm0) to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Main vectorized loop: process 4 doubles at a time using AVX2
    movq    %rdi, %rax
    andq    $-4, %rax           # rax = n rounded down to multiple of 4
    xorl    %ecx, %ecx          # i = 0

.L4loop:
    cmpq    %rax, %rcx
    jge     .Lremainder
    vmovupd (%rsi,%rcx,8), %ymm1   # x[i:i+3]
    vmovupd (%rdx,%rcx,8), %ymm2   # y[i:i+3]
    vmulpd  %ymm0, %ymm1, %ymm1    # a * x[i:i+3]
    vaddpd  %ymm2, %ymm1, %ymm2    # y[i:i+3] + a * x[i:i+3]
    vmovupd %ymm2, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .L4loop

.Lremainder:
    # Handle the remaining (n % 4) elements with scalar code
    cmpq    %rdi, %rcx
    jge     .Ldone
.L1loop:
    movsd   (%rsi,%rcx,8), %xmm3   # x[i]
    movsd   (%rdx,%rcx,8), %xmm4   # y[i]
    mulsd   %xmm0, %xmm3           # a * x[i]
    addsd   %xmm3, %xmm4           # y[i] + a * x[i]
    movsd   %xmm4, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .L1loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
