# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# Computes the maximum over all cells of
#     (|velx| + sqrt(gamma * pressure / density)) / dx
# and returns cfl / maxrate, or DBL_MAX when the maximum rate is zero.
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses only SSE2; no external calls.

    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

# register usage:
#   rdi: n (then running pointer into q)
#   rsi: q
#   rdx: end pointer (q + 56*n)
#   xmm0: dx (temporarily), then running maximum rate, then return value
#   xmm1: cfl (kept throughout)
#   xmm2: 1/dx
#   xmm3, xmm4: scratch

spark_cfldt:
    # end = q + 7*8*n
    movq    %rdi, %rax
    imulq   $56, %rax, %rax
    leaq    (%rsi,%rax), %rdx

    # xmm2 = 1.0 / dx
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2

    # xmm0 = maxrate = 0.0
    xorpd   %xmm0, %xmm0

    jmp     .Lcheck

.Lloop:
    # sound speed = sqrt(gamma * pres / dens)
    # offsets: DENS=0, VELX=8, PRES=32, GAMC=48
    movsd   48(%rdi), %xmm3        # gamma
    mulsd   32(%rdi), %xmm3        # gamma * pressure
    divsd   (%rdi),  %xmm3         # / density
    sqrtsd  %xmm3, %xmm3           # sqrt(...)

    # |x-velocity|
    movsd   8(%rdi), %xmm4
    andpd   .Labsmask(%rip), %xmm4

    # rate = (|velx| + soundspeed) * inv
    addsd   %xmm3, %xmm4
    mulsd   %xmm2, %xmm4

    # maxrate = max(maxrate, rate)
    maxsd   %xmm4, %xmm0

    addq    $56, %rdi              # advance to next cell (7 doubles)

.Lcheck:
    cmpq    %rdx, %rdi
    jb      .Lloop

    # when maxrate is a nonzero number: return cfl / maxrate,
    # otherwise (zero or NaN): return DBL_MAX
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm0
    jne     .Lget                  # maxrate != 0.0
    jp      .Lget                  # maxrate is NaN (treated as != 0)
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Lget:
    divsd   %xmm0, %xmm1           # xmm1 = cfl / maxrate
    movapd  %xmm1, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff     # abs mask for a double
    .quad   0
.Lone:
    .quad   0x3ff0000000000000     # 1.0
.Ldblmax:
    .quad   0x7fefffffffffffff     # DBL_MAX
