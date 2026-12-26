    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    movq    %rdi, %rcx          # rcx = n
    cmpq    $4, %rcx
    jl      .Lscalar_all        # if n < 4, process all scalar

    # Vectorized processing: n4 = n & ~3
    movq    %rcx, %r8
    andq    $-4, %r8            # r8 = n4
    xorq    %r9, %r9            # i = 0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [a, a, a, a]

.Lvector_loop:
    cmpq    %r9, %r8
    jge     .Lvector_done       # if i >= n4, exit
    vmovupd (%rsi,%r9,8), %ymm1 # load 4 x
    vmovupd (%rdx,%r9,8), %ymm2 # load 4 y
    vmulpd  %ymm0, %ymm1, %ymm3 # ymm3 = a * x
    vaddpd  %ymm2, %ymm3, %ymm2 # ymm2 = a*x + y
    vmovupd %ymm2, (%rdx,%r9,8) # store 4 y
    addq    $4, %r9
    jmp     .Lvector_loop

.Lvector_done:
    # remainder = n - n4
    movq    %rcx, %rax
    subq    %r8, %rax           # rax = remainder count
    jz      .Ldone              # if remainder == 0, done

    # scalar loop, starting index = n4 (r9)
.Lscalar_loop:
    cmpq    %rcx, %r9           # while i < n
    jge     .Ldone
    movsd   (%rsi,%r9,8), %xmm1 # load x[i]
    mulsd   %xmm0, %xmm1        # a * x[i]
    movsd   (%rdx,%r9,8), %xmm2 # load y[i]
    addsd   %xmm2, %xmm1        # a*x[i] + y[i]
    movsd   %xmm1, (%rdx,%r9,8) # store y[i]
    incq    %r9
    jmp     .Lscalar_loop

.Lscalar_all:                   # n < 4, process all scalar
    xorq    %r9, %r9            # i = 0
    jmp     .Lscalar_loop       # use same scalar loop

.Ldone:
    ret
    .size axpy, .-axpy
