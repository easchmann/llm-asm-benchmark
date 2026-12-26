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

    # We'll use:
    #   xmm2 = max_rate accumulator
    #   xmm3 = dx, xmm4 = cfl
    #   xmm5 = temp, xmm6 = tmp2

    vmovsd  %xmm0, %xmm3          # dx
    vmovsd  %xmm1, %xmm4          # cfl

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
    # Load density, vx, pressure, gamma for 4 cells
    # cell layout: [rho, vx, vy, vz, p, gamma, e]
    # offsets: 0,1,2,3,4,5,6   (in doubles)
    # We'll use 32-byte loads (4 doubles) for vx, rho, p, gamma

    # rho for 4 cells (0,7,14,21)
    vmovupd (%rax), %ymm0        # rho[c], rho[c+1], rho[c+2], rho[c+3] (first 4 doubles in each cell)
    # But that's actually rho, vx, vy, vz for cell0, then rho for cell1... not what we want.
    # Need to gather: rho = q[7i+0], vx = q[7i+1], p = q[7i+4], gamma = q[7i+5]
    # We'll load with stride 7 doubles (56 bytes) using gather.

    # Use gather for rho, vx, p, gamma
    vmovaps .Lindex0(%rip), %ymm12   # offsets within a 4-group: 0,7,14,21 (in doubles) -> bytes 0,56,112,168
    vmovaps .Lindex1(%rip), %ymm13   # 1,8,15,22 -> bytes 8,64,120,176
    vmovaps .Lindex4(%rip), %ymm14   # 4,11,18,25 -> bytes 32,88,144,200
    vmovaps .Lindex5(%rip), %ymm15   # 5,12,19,26 -> bytes 40,96,152,208

    vgatherdpd %ymm12, (%rax), %ymm0   # rho = (rho0, rho1, rho2, rho3) from offsets 0,7,14,21
    vgatherdpd %ymm13, (%rax), %ymm1   # vx
    vgatherdpd %ymm14, (%rax), %ymm2   # p
    vgatherdpd %ymm15, (%rax), %ymm3   # gamma

    # Compute sound speed: sqrt(gamma * p / rho)
    vmulpd   %ymm2, %ymm3, %ymm4   # gamma * p
    vdivpd   %ymm0, %ymm4, %ymm4   # / rho
    vsqrtpd  %ymm4, %ymm4          # sound speed

    # rate = (|vx| + sound) / dx
    vandpd   .Labsmask(%rip), %ymm1, %ymm1   # |vx|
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
Lscalar_loop:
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
    vandpd   .Labsmask(%rip), %xmm6, %xmm6  # |vx|
    vaddsd   %xmm9, %xmm6, %xmm6  # |vx| + sound
    vdivsd   %xmm3, %xmm6, %xmm6  # / dx

    vmaxsd   %xmm6, %xmm2, %xmm2  # update max

    addq     $56, %rsi            # 7 doubles
    loop     Lscalar_loop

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
.Lindex0:
    .quad 0, 56, 112, 168
.Lindex1:
    .quad 8, 64, 120, 176
.Lindex4:
    .quad 32, 88, 144, 200
.Lindex5:
    .quad 40, 96, 152, 208
.Labsmask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
    .size spark_cfldt, .-spark_cfldt
