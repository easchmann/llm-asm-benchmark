    .text
    .globl dot
    .type dot, @function

 dot:
    # rdi = long n
    # rsi = const double *x
    # rdx = const double *y

    # Zero accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    # If n < 4, skip vector loop
    cmpq    $4, %rdi
    jb      .Lscalar_main

    # Vector loop: process 4 doubles (one ymm = 256 bits) per iteration
    movq    %rdi, %r8
    andq    $-4, %r8              # r8 = n & (-4), rounded down to multiple of 4
    leaq    (%rsi, %r8, 8), %r8   # r8 = x + n_vec * 8 = end address of vector portion
    
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  (%rdx), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi              # advance 4 doubles = 32 bytes
    addq    $32, %rdx
    cmpq    %r8, %rsi
    jb      .Lvector_loop

    # Reduce ymm0 (4 doubles) to xmm0[0]
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = upper 128 bits (elements [2,3])
    vaddpd  %xmm1, %xmm0, %xmm0   # xmm0 = [d0+d2, d1+d3]
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0 = [(d0+d2)+(d1+d3), ...] = total sum in byte 0

.Lscalar_main:
    # Scalar cleanup for n % 4 remaining elements
    movq    %rdi, %rcx
    andq    $3, %rcx
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  (%rdx), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
