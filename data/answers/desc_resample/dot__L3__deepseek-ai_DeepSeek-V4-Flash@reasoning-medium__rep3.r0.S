    .text
    .globl dot
    .type dot, @function
dot:
    # rdi = n (long)
    # rsi = x (const double*)
    # rdx = y (const double*)
    # returns double in xmm0

    testq   %rdi, %rdi          # if n <= 0, return 0.0
    jle     .Lreturn_zero

    movq    %rdi, %rcx          # rcx = n (remaining counter)
    xorl    %eax, %eax          # i = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    cmpq    $4, %rcx
    jl      .Lscalar_loop_start

    # Vectorized loop processing 4 doubles at a time
.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1   # load 4 doubles from x
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1    # multiply
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate
    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lvector_loop

    # Horizontal reduction of the accumulator (4 doubles in ymm0)
    vextractf128 $1, %ymm0, %xmm1  # high 128 bits to xmm1
    vaddpd  %xmm1, %xmm0, %xmm0    # sum low + high (two doubles)
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal pair sum → scalar in low 64 bits

    # Handle remainder (0..3 elements)
    testq   %rcx, %rcx
    jle     .Ldone

.Lscalar_loop_start:
.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1   # load double from x
    movsd   (%rdx,%rax,8), %xmm2   # load double from y
    mulsd   %xmm2, %xmm1, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rax
    decq    %rcx
    jnz     .Lscalar_loop
    jmp     .Ldone

.Lreturn_zero:
    vxorpd  %xmm0, %xmm0, %xmm0

.Ldone:
    ret
    .size dot, .-dot
