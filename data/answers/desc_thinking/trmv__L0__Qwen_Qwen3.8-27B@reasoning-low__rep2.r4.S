    .text
    .globl trmv
    .type trmv, @function

trmv:
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # System V: rdi=n, rsi=L, rdx=x, rcx=y
    movq    %rdi, %r14
    testq   %r14, %r14
    jle     .Ldone

    xorq    %r12, %r12              # r12 = i = 0

.Louter:
    # r13 = &L[i*n]
    movq    %r12, %r13
    imulq   %r14, %r13
    leaq    (%rsi, %r13, 8), %r13

    # count = i + 1
    movq    %r12, %r11
    incq    %r11

    # Split: AVX iterations and scalar tail
    movq    %r11, %r10
    andq    $3, %r10                # r10 = (i+1) % 4
    movq    %r11, %r15
    shrq    $2, %r15                # r15 = (i+1) / 4

    # Pointers
    movq    %r13, %r8               # r8 = L row pointer
    movq    %rdx, %r9               # r9 = x pointer

    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm1, %xmm1, %xmm1

.Lavx:
    testq   %r15, %r15
    jz      .Lscalar_start
    vmovupd (%r8), %ymm2
    vmulpd  (%r9), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $32, %r8
    addq    $32, %r9
    decq    %r15
    jmp     .Lavx

.Lscalar_start:
    testq   %r10, %r10
    jz      .Lreduce
.Lscalar:
    vmovsd  (%r8), %xmm2
    vmulsd  (%r9), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %r8
    addq    $8, %r9
    decq    %r10
    jnz     .Lscalar

.Lreduce:
    # Horizontal sum of ymm0 = [s0, s1, s2, s3]
    vextractf128 $1, %ymm0, %xmm3   # xmm3 = [s2, s3]
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = [s0, s1]
    vaddpd  %xmm3, %xmm0, %xmm0     # xmm0 = [s0+s2, s1+s3]
    shufpd  $5, %xmm0, %xmm3        # xmm3 = [b, b]
    vaddpd  %xmm3, %xmm0, %xmm0     # xmm0[0] = (s0+s2)+(s1+s3)

    # Add scalar tail
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store y[i]
    vmovsd  %xmm0, (%rcx, %r12, 8)

    incq    %r12
    cmpq    %r14, %r12
    jl      .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    ret

    .size trmv, .-trmv
