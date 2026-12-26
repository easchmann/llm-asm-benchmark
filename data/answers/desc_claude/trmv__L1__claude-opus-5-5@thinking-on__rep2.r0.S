# void trmv(long n, const double *L, const double *x, double *y)
# Computes y[i] = sum_{j=0..i} L[i*n + j] * x[j]
#   rdi = n, rsi = L, rdx = x, rcx = y
# Uses AVX only (no FMA). Uses only caller-saved registers.

    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r9               # r9 = pointer to the current row of L
    leaq    (,%rdi,8), %r10         # r10 = row stride in bytes
    xorq    %r8, %r8                # r8 = i

.Lrow:
    leaq    1(%r8), %r11            # r11 = len = i + 1
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator 0
    vxorpd  %ymm2, %ymm2, %ymm2     # accumulator 1
    xorq    %rax, %rax              # rax = j

    # Main loop: 8 elements per iteration, two accumulators
    movq    %r11, %rsi
    andq    $-8, %rsi               # rsi = len rounded down to a multiple of 8
    jz      .Lvec4
.Lvec8:
    vmovupd   (%r9,%rax,8), %ymm1
    vmovupd 32(%r9,%rax,8), %ymm3
    vmulpd    (%rdx,%rax,8), %ymm1, %ymm1
    vmulpd  32(%rdx,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    addq    $8, %rax
    cmpq    %rsi, %rax
    jb      .Lvec8

.Lvec4:
    # At most one block of 4 remains
    leaq    4(%rax), %rsi
    cmpq    %r11, %rsi
    ja      .Lreduce
    vmovupd (%r9,%rax,8), %ymm1
    vmulpd  (%rdx,%rax,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %rsi, %rax

.Lreduce:
    # Horizontal sum of both accumulators into xmm0[0]
    vaddpd      %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd      %xmm1, %xmm0, %xmm0
    vunpckhpd   %xmm0, %xmm0, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0

    # Scalar tail: 0 to 3 remaining elements
    cmpq    %r11, %rax
    jae     .Lstore
.Ltail:
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %r11, %rax
    jb      .Ltail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)

    addq    %r10, %r9               # advance to the next row
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lrow

    vzeroupper
.Ldone:
    ret
    .size   trmv, .-trmv

    .section .note.GNU-stack,"",@progbits
