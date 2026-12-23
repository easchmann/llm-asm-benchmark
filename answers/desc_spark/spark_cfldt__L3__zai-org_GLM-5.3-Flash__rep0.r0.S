    .text
    .globl  spark_cfldt
    .type   spark_cfldt,@function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
# xmm1 kept untouched until final division (holds cfl)
spark_cfldt:
    test    rdi, rdi
    jle     .Lzero_pos              # n >= 1 guaranteed, but be safe
    movsd   xmm2, xmm0              # xmm2 = dx
    movsd   xmm3, .Lone(%rip)       # 1.0
    divsd   xmm3, xmm2              # xmm3 = 1/dx
    xorpd   xmm2, xmm2              # xmm2 = max rate (init 0.0)
    add     rsi, 56                 # skip first cell's bytes? no: pre-advance trick unused; next loop reads at rsi
    sub     rsi, 56                 # (keep rsi at base of first cell)
.Lloop:
    movsd   xmm0, 32[rsi]           # pressure
    mulsd   xmm0, 40[rsi]           # gamma * p
    divsd   xmm0, 0[rsi]            # gamma * p / rho
    sqrtsd  xmm0, xmm0              # sound speed
    movsd   xmm4, 8[rsi]            # x-velocity
    andpd   xmm4, .Labs(%rip)       # |vx|
    addsd   xmm0, xmm4              # |vx| + cs
    mulsd   xmm0, xmm3              # rate = (|vx| + cs) / dx
    maxsd   xmm2, xmm0              # running maximum
    add     rsi, 56
    dec     rdi
    jnz     .Lloop

    # if max rate == 0.0 -> return DBL_MAX
    xorpd   xmm0, xmm0
    maxsd   xmm0, xmm2              # clear possible -0.0 to +0.0 (no-op otherwise)
    pxor    xmm3, xmm3
    ucomisd xmm0, xmm3
    jne     .Ldiv                   # nonzero
    jnp     .Ldiszero
    # NaN case falls through to divide path (paranoia; cannot happen here)
.Ldiv:
    movsd   xmm0, xmm1              # cfl
    divsd   xmm0, xmm2              # cfl / max_rate
    ret
.Ldiszero:
    movq    xmm0, .Ldblmax(%rip)    # DBL_MAX
    ret
.Lzero_pos:
    movq    xmm0, .Ldblmax(%rip)
    ret

    .section .rodata.cst16,"aM",@progbits,16
    .align  16
.Labs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff      # abs-value mask for andpd (16 bytes)

    .section .rodata
.Lone:
    .double 1.0
.Ldblmax:
    .quad   0x7fefffffffffffff      # DBL_MAX

    .size   spark_cfldt, .-spark_cfldt
