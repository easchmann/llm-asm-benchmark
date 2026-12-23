.section .rodata
.align 16
sign_mask:
    .quad 0x7fffffffffffffff      # mask to clear sign bit (for fabs)
dbl_max:
    .quad 0x7fefffffffffffff      # DBL_MAX

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
.align 16
spark_cfldt:
    # Arguments (System V AMD64):
    #   rdi = n (long)
    #   rsi = q (const double*)
    #   xmm0 = dx (double)
    #   xmm1 = cfl (double)
    # Return value in xmm0.

    # Save dx and cfl in caller-saved XMM registers
    movapd  %xmm0, %xmm4          # xmm4 = dx
    movapd  %xmm1, %xmm5          # xmm5 = cfl

    # Load sign mask for fabs
    movsd   sign_mask(%rip), %xmm2

    # Initialize max_rate = 0.0
    xorpd   %xmm3, %xmm3          # xmm3 = max_rate

    # Loop counter
    mov     %rdi, %rcx            # rcx = n
    test    %rcx, %rcx
    jle     .Ldone                # n >= 1 per spec, but guard anyway

.Lloop:
    # Load cell data (7 doubles per cell, stride 56 bytes)
    # density  = q[0]
    movsd   (%rsi), %xmm0
    # x-velocity = q[1]
    movsd   8(%rsi), %xmm1
    # pressure = q[4]
    movsd   32(%rsi), %xmm7
    # gamma    = q[5]
    movsd   40(%rsi), %xmm6

    # |vx|
    andpd   %xmm2, %xmm1          # xmm1 = |vx|

    # sound_speed = sqrt(gamma * pressure / density)
    mulsd   %xmm7, %xmm6          # xmm6 = gamma * pressure
    divsd   %xmm0, %xmm6          # xmm6 = gamma*pressure/density
    sqrtsd  %xmm6, %xmm6          # xmm6 = sound_speed

    # rate = (|vx| + sound_speed) / dx
    addsd   %xmm1, %xmm6          # xmm6 = |vx| + sound_speed
    divsd   %xmm4, %xmm6          # xmm6 = rate

    # max_rate = max(max_rate, rate)
    maxsd   %xmm6, %xmm3

    # Advance to next cell
    addq    $56, %rsi             # 7 * 8 = 56 bytes
    decq    %rcx
    jne     .Lloop

.Ldone:
    # If max_rate == 0 return DBL_MAX, else return cfl / max_rate
    xorpd   %xmm0, %xmm0          # xmm0 = 0.0
    ucomisd %xmm3, %xmm0          # compare max_rate with 0
    je      .Lzero_max

    divsd   %xmm3, %xmm5          # xmm5 = cfl / max_rate
    movapd  %xmm5, %xmm0          # return value in xmm0
    ret

.Lzero_max:
    movsd   dbl_max(%rip), %xmm0  # return DBL_MAX
    ret

.size spark_cfldt, .-spark_cfldt
