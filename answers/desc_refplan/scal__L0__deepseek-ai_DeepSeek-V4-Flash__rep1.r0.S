    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    testq   %rdi, %rdi
    jle     .Ldone          # n <= 0, nothing to do

    # Broadcast a to all 4 lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Compute number of vector iterations: rcx = 0, rax = n - (n % 4)
    movq    $0, %rcx        # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax       # rax = n & -4 (largest multiple of 4 <= n)

    # Vector loop: process 4 doubles at a time
    cmpq    %rcx, %rax
    jle     .Lscalar        # if rax <= 0, skip vector loop
.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1    # load 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1     # multiply by a
    vmovupd %ymm1, (%rsi,%rcx,8)    # store back
    addq    $4, %rcx
    cmpq    %rcx, %rax
    jg      .Lvector

    # Scalar loop for the remaining 0-3 elements
.Lscalar:
    cmpq    %rcx, %rdi
    jle     .Ldone          # if i >= n, done
.Lscalar_loop:
    vmovsd  (%rsi,%rcx,8), %xmm1    # load one double
    vmulsd  %xmm0, %xmm1, %xmm1     # multiply by a (scalar)
    vmovsd  %xmm1, (%rsi,%rcx,8)    # store back
    incq    %rcx
    cmpq    %rcx, %rdi
    jg      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
