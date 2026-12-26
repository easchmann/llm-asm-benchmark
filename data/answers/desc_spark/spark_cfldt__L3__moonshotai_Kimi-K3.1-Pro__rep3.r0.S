    .text
    .p2align 4
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # xmm0 = dx, xmm1 = cfl
    # xmm2 holds the maximum of |u_x| + sound_speed.
    xorpd   %xmm2, %xmm2

    # Low-quadword mask for clearing the sign bit of a double.
    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm6

    .p2align 4
.Lcell_loop:
    # sound speed = sqrt(gamma * pressure / density)
    movsd   32(%rsi), %xmm3
    mulsd   40(%rsi), %xmm3
    divsd   (%rsi), %xmm3
    sqrtsd  %xmm3, %xmm3

    # speed = fabs(x_velocity) + sound_speed
    movsd   8(%rsi), %xmm5
    andpd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    maxsd   %xmm5, %xmm2

    addq    $56, %rsi               # seven doubles per cell
    decq    %rdi
    jnz     .Lcell_loop

    # dx is positive, so the scaling can be applied after maximizing.
    divsd   %xmm0, %xmm2            # xmm2 = largest rate

    # Return DBL_MAX when the largest rate is either +0 or -0.
    pxor    %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jp      .Lnonzero_rate
    je      .Lzero_rate

.Lnonzero_rate:
    movsd   %xmm1, %xmm0
    divsd   %xmm2, %xmm0
    ret

.Lzero_rate:
    movsd   .Ldbl_max(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.Ldbl_max:
    .quad   0x7fefffffffffffff

    .section .note.GNU-stack,"",@progbits
