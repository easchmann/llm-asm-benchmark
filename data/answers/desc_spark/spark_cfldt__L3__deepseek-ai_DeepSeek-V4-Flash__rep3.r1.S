    .text
    .globl spark_cfldt
    .type spark_cfldt, @function

# spark_cfldt(long n, const double *q, double dx, double cfl)
#   n      -> %rdi
#   q      -> %rsi
#   dx     -> %xmm0
#   cfl    -> %xmm1
# returns in %xmm0

spark_cfldt:
    pushq   %rbp
    movq    %rsp, %rbp

    # Save dx and cfl
    vmovsd  %xmm0, %xmm3          # dx
    vmovsd  %xmm1, %xmm4          # cfl

    # Initialize max_rate = 0.0
    xorps   %xmm2, %xmm2          # max_rate = 0.0
    movq    %rdi, %rcx            # n
    testq   %rcx, %rcx
    jle     .Ldone                # safety, n >= 1 anyway

    # Process 4 cells at a time with AVX2
    movq    %rsi, %rax            # q pointer
    movq    %rcx, %rdx            # n

    # Loop for chunks of 4
    xorl    %r8d, %r8d            # i = 0 counter for 4-cell chunks
    movq    %rdx, %r9
    shrq    $2, %r9               # number of 4-cell blocks
    testq   %r9, %r9
    jz      .Lscalar             # if n<4, go scalar

    vbroadcastsd %xmm3, %ymm10   # ymm10 = dx (replicated)
    vbroadcastsd %xmm4, %ymm11   # ymm11 = cfl (replicated, unused for max)

.Lloop4:
    # Gather rho, vx, p, gamma for 4 cells
    # offsets for 4 cells with stride 7 doubles (56 bytes)
    # rho at offsets 0, 7, 14, 21
    # vx  at offsets 1, 8, 15, 22
    # p   at offsets 4, 11, 18, 25
    # gamma at offsets 5, 12, 19, 26

    # Load indices for gathers
    leaq    idx0(%rip), %rcx
    vmovaps (%rcx), %ymm12        # offsets 0, 7, 14, 21 (in bytes: 0, 56, 112, 168)
    leaq    idx1(%rip), %rcx
    vmovaps (%rcx), %ymm13        # offsets 1, 8, 15, 22 (in bytes: 8, 64, 120, 176)
    leaq    idx4(%rip), %rcx
    vmovaps (%rcx), %ymm14        # offsets 4, 11, 18, 25 (in bytes: 32, 88, 144, 200)
    leaq    idx5(%rip), %rcx
    vmovaps (%rcx), %ymm15        # offsets 5, 12, 19, 26 (in bytes: 40, 96, 152, 208)

    vgatherdpd %ymm12, (%rax), %ymm0   # rho = (rho0, rho1, rho2, rho3)
    vgatherdpd %ymm13, (%rax), %ymm1   # vx
    vgatherdpd %ymm14, (%rax), %ymm2   # p
    vgatherdpd %ymm15, (%rax), %ymm3   # gamma

    # Compute sound speed: sqrt(gamma * p / rho)
    vmulpd   %ymm2, %ymm3, %ymm4   # gamma * p
    vdivpd   %ymm0, %ymm4, %ymm4   # / rho
    vsqrtpd  %ymm4, %ymm4          # sound speed

    # rate = (|vx| + sound) / dx
    leaq    absmask(%rip), %rcx
    vandpd   (%rcx), %ymm1, %ymm1  # |vx|
    vaddpd   %ymm4, %ymm1, %ymm1   # |vx| + sound
    vdivpd   %ymm10, %ymm1, %ymm1   # / dx

    # update max
    vmaxpd   %ymm1, %ymm2, %ymm2   # max

    # advance pointer by 7*4 = 28 doubles = 224 bytes
    addq     $224, %rax
    addq     $1, %r8
    cmpq     %r9, %r8
    jl       .Lloop4

    # Reduce ymm2 to scalar max in xmm2
    vextractf128 $1, %ymm2, %xmm5
    vmaxpd   %xmm5, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm5
    vmaxsd   %xmm5, %xmm2, %xmm2

    # Remaining cells (n % 4)
    movq     %rdx, %r9
    andq     $3, %r9
    jz       .Ldone

.Lscalar:
    # Process remaining cells one by one
    movq     %r9, %rcx
    movq     %rax, %rsi           # current pointer (already advanced)
.Lscalar_loop:
    # cell i: q + 7*i
    movsd    (%rsi), %xmm5       # rho
    movsd    8(%rsi), %xmm6      # vx
    movsd    32(%rsi), %xmm7     # p
    movsd    40(%rsi), %xmm8     # gamma

    # sound = sqrt(gamma * p / rho)
    vmulsd   %xmm7, %xmm8, %xmm9  # gamma * p
    vdivsd   %xmm5, %xmm9, %xmm9  # / rho
    vsqrtsd  %xmm9, %xmm9, %xmm9  # sqrt

    # rate = (|vx| + sound) / dx
    leaq    absmask(%rip), %rcx
    vandpd   (%rcx), %xmm6, %xmm6  # |vx|
    vaddsd   %xmm9, %xmm6, %xmm6  # |vx| + sound
    vdivsd   %xmm3, %xmm6, %xmm6  # / dx

    vmaxsd   %xmm6, %xmm2, %xmm2  # update max

    addq     $56, %rsi            # 7 doubles
    loop     .Lscalar_loop

.Ldone:
    # if max_rate == 0 return DBL_MAX, else return cfl / max_rate
    vxorpd   %xmm5, %xmm5, %xmm5
    vucomisd %xmm2, %xmm5         # compare max_rate with 0
    jne      .Lnormal
    # max_rate == 0
    movq     $0x7fefffffffffffff, %rax
    movq     %rax, %xmm0          # DBL_MAX
    jmp      .Lexit

.Lnormal:
    vdivsd   %xmm2, %xmm4, %xmm0  # cfl / max_rate

.Lexit:
    # restore stack and return
    vzeroupper
    popq     %rbp
    ret

    .section .rodata
idx0:
    .quad 0, 56, 112, 168
idx1:
    .quad 8, 64, 120, 176
idx4:
    .quad 32, 88, 144, 200
idx5:
    .quad 40, 96, 152, 208
absmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
    .size spark_cfldt, .-spark_cfldt
