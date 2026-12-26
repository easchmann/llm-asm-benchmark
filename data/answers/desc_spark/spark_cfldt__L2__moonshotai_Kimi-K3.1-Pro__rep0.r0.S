        .text
        .globl  spark_cfldt
        .type   spark_cfldt, @function
spark_cfldt:
        # xmm2 = lambda = 1.0 / dx
        movabsq $0x3ff0000000000000, %rax
        movq    %rax, %xmm2
        divsd   %xmm0, %xmm2

        # xmm7 = mask for clearing the sign bit of x-velocity
        movabsq $0x7fffffffffffffff, %rax
        movq    %rax, %xmm7

        # xmm3 = R*, initially zero
        xorpd   %xmm3, %xmm3

        .p2align 4
.Lcell_loop:
        # xmm6 = (gamma * pressure) / density
        movsd   0(%rsi), %xmm4
        movsd   32(%rsi), %xmm5
        movsd   40(%rsi), %xmm6
        mulsd   %xmm5, %xmm6
        divsd   %xmm4, %xmm6

        # xmm4 = |u| + sqrt(a^2)
        sqrtsd  %xmm6, %xmm6
        movsd   8(%rsi), %xmm4
        andpd   %xmm7, %xmm4
        addsd   %xmm6, %xmm4

        # xmm4 = R_i = s_i * lambda
        mulsd   %xmm2, %xmm4

        # Compare cfl * R_i with cfl * R*.
        movapd  %xmm4, %xmm5
        mulsd   %xmm1, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm1, %xmm6
        comisd  %xmm6, %xmm5
        jbe     .Lnext_cell

        movapd  %xmm4, %xmm3

.Lnext_cell:
        addq    $56, %rsi
        decq    %rdi
        jne     .Lcell_loop

        # Return cfl / R* when R* is nonzero, otherwise DBL_MAX.
        xorpd   %xmm4, %xmm4
        ucomisd %xmm4, %xmm3
        jp      .Ldivide
        je      .Lzero_rstar

.Ldivide:
        movapd  %xmm1, %xmm0
        divsd   %xmm3, %xmm0
        ret

.Lzero_rstar:
        movabsq $0x7fefffffffffffff, %rax
        movq    %rax, %xmm0
        ret

        .size   spark_cfldt, .-spark_cfldt
        .section .note.GNU-stack,"",@progbits
