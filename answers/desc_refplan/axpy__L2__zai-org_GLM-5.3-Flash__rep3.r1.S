# void axpy(long n, double a, const double *x, double *y)
# y[i] = a * x[i] + y[i] for i in [0, n)
# System V AMD64: n in rdi, a in xmm0, x in rsi, y in rdx
# GNU assembler (AT&T syntax), Linux x86-64

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # rax = n & ~3  (n rounded down to a multiple of 4: end of vector part)
    movq    %rdi, %rax
    andq    $-4, %rax

    # broadcast a into all four lanes of ymm0
    # (the low lane keeps a, available for the scalar tail via xmm0)
    vbroadcastsd %xmm0, %ymm0

    xorq    %rcx, %rcx                  # i = 0

.Lvector_loop:
    cmpq    %rax, %rcx
    jae     .Lscalar_start              # pre-test: skip if no full vectors
    vmulpd  (%rsi,%rcx,8), %ymm0, %ymm1 # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)        # store back (unaligned is OK)
    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_start:
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jae     .Ldone                      # pre-test: skip if no remainder
    vmulsd  (%rsi,%rcx,8), %xmm0, %xmm1 # xmm1 = a * x[i] (VEX scalar form)
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)        # y[i] = result
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
