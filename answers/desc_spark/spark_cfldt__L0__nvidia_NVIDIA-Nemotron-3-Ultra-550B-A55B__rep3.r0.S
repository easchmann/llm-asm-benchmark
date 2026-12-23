/* spark_cfldt.S - x86-64 implementation of spark_cfldt */
.section .rodata
.align 16
one:        .quad 0x3ff0000000000000      # 1.0
zero:       .quad 0x0000000000000000      # 0.0
abs_mask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff  # sign-bit mask for |x|
dbl_max:    .quad 0x7fefffffffffffff      # DBL_MAX

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    /* Arguments (System V AMD64 ABI):
       rdi = n (long)
       rsi = q (const double*)
       xmm0 = dx (double)
       xmm1 = cfl (double)
       Returns double in xmm0.
    */

    /* Compute inv = 1.0 / dx */
    movapd  %xmm0, %xmm2          # xmm2 = dx
    movsd   one(%rip), %xmm3      # xmm3 = 1.0
    divsd   %xmm2, %xmm3          # xmm3 = inv = 1.0/dx

    /* maxrate = 0.0 */
    xorpd   %xmm4, %xmm4          # xmm4 = maxrate

    /* Early exit if n <= 0 (though n >= 1 per spec) */
    test    %rdi, %rdi
    jle     .Lend_loop

    /* Set up loop: r8 = current cell pointer, rcx = index */
    mov     %rsi, %r8
    xor     %rcx, %rcx

.Lloop:
    /* Load cell data: 7 doubles per cell, offsets in bytes */
    movsd   0(%r8),   %xmm5       # dens   (index 0)
    movsd   8(%r8),   %xmm6       # velx   (index 1)
    movsd   32(%r8),  %xmm7       # pres   (index 4)
    movsd   40(%r8),  %xmm8       # gamma  (index 5)

    /* u = |velx| */
    andpd   abs_mask(%rip), %xmm6 # clear sign bit

    /* tmp = gamma * pres / dens */
    mulsd   %xmm7, %xmm8          # gamma * pres
    divsd   %xmm5, %xmm8          # / dens

    /* sqrt_tmp = sqrt(tmp) */
    sqrtsd  %xmm8, %xmm8

    /* rate = (u + sqrt_tmp) * inv */
    addsd   %xmm8, %xmm6
    mulsd   %xmm3, %xmm6

    /* maxrate = max(maxrate, rate) */
    maxsd   %xmm6, %xmm4

    /* Advance to next cell */
    add     $56, %r8              # 7 * sizeof(double) = 56
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lloop

.Lend_loop:
    /* If maxrate == 0.0 return DBL_MAX, else return cfl / maxrate */
    ucomisd zero(%rip), %xmm4
    je      .Lreturn_dblmax

    divsd   %xmm4, %xmm1          # xmm1 = cfl / maxrate
    movapd  %xmm1, %xmm0
    ret

.Lreturn_dblmax:
    movsd   dbl_max(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
