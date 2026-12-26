.section .rodata
.align 8
abs_mask: .quad 0x7FFFFFFFFFFFFFFF   // sign-bit mask for absolute value
one:      .quad 0x3FF0000000000000   // 1.0
dbl_max:  .quad 0x7FEFFFFFFFFFFFFF   // DBL_MAX

.section .text
.globl spark_cfldt
.type  spark_cfldt, @function
spark_cfldt:
    // Arguments (System V AMD64):
    //   rdi = n (long)
    //   rsi = q (const double*)
    //   xmm2 = dx (double)
    //   xmm3 = cfl (double)
    // Return: xmm0 = double

    // Compute 1/dx once
    movsd  one(%rip), %xmm4
    divsd  %xmm2, %xmm4          // xmm4 = 1/dx

    // max_rate = 0
    xorps  %xmm1, %xmm1

    // Loop counter
    mov    %rdi, %rcx
    test   %rcx, %rcx
    jle    .Lend_loop            // n >= 1 per spec, but handle n<=0 gracefully

.Loop:
    // Load gamma (offset 5*8 = 40)
    movsd  40(%rsi), %xmm5
    // Load pressure (offset 4*8 = 32)
    movsd  32(%rsi), %xmm0
    mulsd  %xmm5, %xmm0          // gamma * pressure
    // Load density (offset 0)
    movsd  (%rsi), %xmm5
    divsd  %xmm5, %xmm0          // gamma*pressure/density
    sqrtsd %xmm0, %xmm0          // sound_speed

    // Load x-velocity (offset 1*8 = 8)
    movsd  8(%rsi), %xmm5
    andpd  abs_mask(%rip), %xmm5 // fabs(vx)
    addsd  %xmm0, %xmm5          // fabs(vx) + sound_speed
    mulsd  %xmm4, %xmm5          // rate = (fabs(vx)+sound_speed)/dx
    maxsd  %xmm5, %xmm1          // max_rate = max(max_rate, rate)

    add    $56, %rsi             // advance to next cell (7 doubles * 8 bytes)
    dec    %rcx
    jnz    .Loop

.Lend_loop:
    // If max_rate == 0 return DBL_MAX, else return cfl / max_rate
    xorpd  %xmm0, %xmm0
    ucomisd %xmm0, %xmm1
    je     .Lzero

    movsd  %xmm3, %xmm0          // cfl
    divsd  %xmm1, %xmm0          // cfl / max_rate
    ret

.Lzero:
    movsd  dbl_max(%rip), %xmm0
    ret

.size spark_cfldt, .-spark_cfldt
