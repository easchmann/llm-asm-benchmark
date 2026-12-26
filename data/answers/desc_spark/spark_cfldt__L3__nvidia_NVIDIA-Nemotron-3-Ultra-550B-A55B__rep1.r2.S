.section .rodata
.align 16
const_one:        .quad 0x3ff0000000000000      # 1.0
const_dbl_max:    .quad 0x7fefffffffffffff      # DBL_MAX
const_abs_mask:   .quad 0x7fffffffffffffff, 0xffffffffffffffff  # absolute value mask

.section .text
.align 16
.globl spark_cfldt
.type spark_cfldt, @function

spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    # Returns double in xmm0

    mov     %rdi, %rcx                    # loop counter = n
    vmovsd  %xmm1, %xmm3                  # save cfl in xmm3
    vxorpd  %xmm5, %xmm5, %xmm5           # zero xmm5
    vmovq   const_one(%rip), %xmm5        # load 1.0 into xmm5 (lower 64 bits)
    vdivsd  %xmm0, %xmm5, %xmm2           # xmm2 = 1.0 / dx (inv_dx)
    vmovdqa const_abs_mask(%rip), %xmm10  # load absolute value mask
    vxorpd  %xmm4, %xmm4, %xmm4           # max_rate = 0.0

    test    %rcx, %rcx
    jz      .Lafter_loop                  # n >= 1 per spec, but safe

.Lloop:
    vmovsd  (%rsi), %xmm5                 # density
    vmovsd  8(%rsi), %xmm6                # x-velocity
    vmovsd  32(%rsi), %xmm7               # pressure
    vmovsd  40(%rsi), %xmm8               # gamma

    vandpd  %xmm10, %xmm6, %xmm6          # |x-velocity| (clear sign bit)
    vmulsd  %xmm8, %xmm7, %xmm7           # gamma * pressure
    vdivsd  %xmm5, %xmm7, %xmm7           # (gamma*pressure)/density
    vsqrtsd %xmm7, %xmm7, %xmm7           # sound speed = sqrt(...)
    vaddsd  %xmm6, %xmm7, %xmm7           # |u| + c
    vmulsd  %xmm2, %xmm7, %xmm7           # rate = (|u|+c) * inv_dx
    vmaxsd  %xmm7, %xmm4, %xmm4           # max_rate = max(max_rate, rate)

    add     $56, %rsi                     # advance to next cell (7*8)
    dec     %rcx
    jnz     .Lloop

.Lafter_loop:
    vxorpd  %xmm5, %xmm5, %xmm5           # zero
    vucomisd %xmm5, %xmm4                 # compare max_rate with 0
    jp      .Lnot_zero                    # unordered (NaN) -> treat as non-zero
    je      .Lmax_rate_zero               # max_rate == 0

.Lnot_zero:
    vdivsd  %xmm4, %xmm3, %xmm0           # xmm0 = cfl / max_rate
    ret

.Lmax_rate_zero:
    vmovq   const_dbl_max(%rip), %xmm0    # return DBL_MAX
    ret

.size spark_cfldt, .-spark_cfldt
