# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# Computes maxrate = max over all cells of
#     (|velx| + sqrt(gamma * pressure / density)) * (1.0 / dx)
# where cells are updated exactly as in the C reference: the comparison
# is done on rate * cfl vs maxrate * cfl (the rounding of those products
# can affect which cell's rate is kept), and returns
#     maxrate != 0.0 ? cfl / maxrate : DBL_MAX
#
# Cell layout (7 consecutive doubles): dens, velx, vely, velz, pres, gamma, rhoe
# Offsets within a cell: DENS=0, VELX=8, PRES=32, GAMC=48, stride = 56 bytes.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses only SSE2; no external calls, no stack use, no memory constants.
#
# Register usage:
#   rdi: n (copied to rcx)
#   rsi: q (copied to r8)
#   rcx: loop counter
#   r8:  running pointer into q
#   rax: scratch for synthesizing constants
#   xmm0: dx on entry, then running maximum rate, then return value
#   xmm1: cfl (kept throughout)
#   xmm2: 1/dx
#   xmm3, xmm4: scratch (sound speed, velocity/rate)
#   xmm5: absolute-value mask
#   xmm6, xmm7: scratch (rate*cfl, maxrate*cfl)

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function
    .p2align 4

spark_cfldt:
    movq    %rsi, %r8              # r8 = q (running cell pointer)
    movq    %rdi, %rcx             # rcx = n (loop counter)

    # xmm2 = 1.0 / dx
    movabsq $0x3ff0000000000000, %rax    # bit pattern of 1.0
    movq    %rax, %xmm2
    divsd   %xmm0, %xmm2

    # xmm5 = abs mask for the low double
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm5

    # xmm0 = maxrate = 0.0
    xorpd   %xmm0, %xmm0

.Lloop:
    # sound speed = sqrt(gamma * pressure / density)
    movsd   48(%r8), %xmm3         # gamma
    mulsd   32(%r8), %xmm3         # gamma * pressure
    divsd   0(%r8), %xmm3          # / density
    sqrtsd  %xmm3, %xmm3

    # |x-velocity|
    movsd   8(%r8), %xmm4          # velx
    andpd   %xmm5, %xmm4           # |velx|

    # rate = (|velx| + soundspeed) * (1/dx)
    addsd   %xmm3, %xmm4
    mulsd   %xmm2, %xmm4           # xmm4 = rate

    # compare rate * cfl > maxrate * cfl (replicating the C rounding)
    movapd  %xmm4, %xmm6
    mulsd   %xmm1, %xmm6           # rate * cfl
    movapd  %xmm0, %xmm7
    mulsd   %xmm1, %xmm7           # maxrate * cfl
    ucomisd %xmm7, %xmm6           # compare (rate*cfl) with (maxrate*cfl)
    ja      .Lkeep                 # not greater (or unordered/NaN) -> keep maxrate
    movapd  %xmm4, %xmm0           # maxrate = rate
.Lkeep:
    addq    $56, %r8               # advance to next cell (7 doubles)
    decq    %rcx
    jne     .Lloop

    # when maxrate != 0.0: return cfl / maxrate; otherwise return DBL_MAX
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0           # compare maxrate with 0.0
    jne     .Ldiv                  # maxrate != 0.0
    jp      .Ldiv                  # unordered counts as != 0.0 too
    movabsq $0x7fefffffffffffff, %rax    # bit pattern of DBL_MAX
    movq    %rax, %xmm0
    ret
.Ldiv:
    divsd   %xmm0, %xmm1           # cfl / maxrate
    movapd  %xmm1, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt
