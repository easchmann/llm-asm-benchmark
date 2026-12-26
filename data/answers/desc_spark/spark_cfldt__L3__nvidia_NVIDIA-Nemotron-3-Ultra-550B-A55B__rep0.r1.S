.section .rodata
.align 16
one:        .double 1.0
abs_mask:   .quad 0x7fffffffffffffff, 0x7fffffffffffffff
db_max:     .double 1.7976931348623157e+308

.section .text
.globl spark_cfldt
.type spark_cfldt, @function
spark_cfldt:
    # rdi = n (long)
    # rsi = q (const double*)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    # Return value in xmm0

    # Save cfl in xmm7 (caller-saved)
    vmovapd %xmm1, %xmm7

    # Compute inv_dx = 1.0 / dx
    vmovsd  one(%rip), %xmm3        # xmm3 = 1.0
    vdivsd  %xmm0, %xmm3, %xmm3     # xmm3 = inv_dx

    # Load DBL_MAX into xmm5
    vmovsd  db_max(%rip), %xmm5

    # Initialize max_rate = 0.0 in xmm2
    vxorpd  %xmm2, %xmm2, %xmm2

    # Set up loop: r8 = pointer to current cell, r9 = loop counter
    mov     %rsi, %r8
    mov     %rdi, %r9
    test    %r9, %r9
    jle     .Lcheck_max             # n >= 1 per spec, but be safe

.Lloop:
    # Load density (offset 0)
    vmovsd  (%r8), %xmm4
    # Load x-velocity (offset 8)
    vmovsd  8(%r8), %xmm0
    # Load pressure (offset 32)
    vmovsd  32(%r8), %xmm1
    # Load gamma (offset 40)
    vmovsd  40(%r8), %xmm6

    # sound_speed = sqrt(gamma * pressure / density)
    vmulsd  %xmm6, %xmm1, %xmm1     # pressure * gamma
    vdivsd  %xmm4, %xmm1, %xmm1     # / density
    vsqrtsd %xmm1, %xmm1, %xmm1     # sound_speed in xmm1

    # |vx|
    vandpd  abs_mask(%rip), %xmm0, %xmm0

    # rate = (|vx| + sound_speed) * inv_dx
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0

    # max_rate = max(max_rate, rate)
    vmaxsd  %xmm0, %xmm2, %xmm2

    # Next cell
    add     $56, %r8                # 7 doubles * 8 bytes = 56
    dec     %r9
    jne     .Lloop

.Lcheck_max:
    # If max_rate == 0 return DBL_MAX else return cfl / max_rate
    vxorpd  %xmm0, %xmm0, %xmm0     # zero
    vucomisd %xmm0, %xmm2           # compare max_rate with 0
    jbe     .Lreturn_max            # if max_rate <= 0 (i.e., 0) jump

    # cfl / max_rate
    vdivsd  %xmm2, %xmm7, %xmm0
    ret

.Lreturn_max:
    vmovapd %xmm5, %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
