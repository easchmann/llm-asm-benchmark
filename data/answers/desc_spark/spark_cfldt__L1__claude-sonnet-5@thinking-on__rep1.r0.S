        .section .rodata
        .align 16
abs_mask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
dbl_max:
        .quad 0x7fefffffffffffff

        .text
        .globl spark_cfldt
        .type spark_cfldt, @function
spark_cfldt:
        # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
        xorpd   %xmm13, %xmm13      # maxrate = 0
        movsd   %xmm1, %xmm14       # keep cfl
        movsd   %xmm0, %xmm15       # keep dx

        xorq    %rcx, %rcx
        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:
        movq    %rcx, %rax
        imulq   $56, %rax
        leaq    (%rsi,%rax), %rdx

        movsd   (%rdx), %xmm2       # rho
        movsd   8(%rdx), %xmm3      # u
        movsd   32(%rdx), %xmm4     # p
        movsd   40(%rdx), %xmm5     # gamma

        mulsd   %xmm5, %xmm4        # gamma*p
        divsd   %xmm2, %xmm4        # gamma*p/rho
        sqrtsd  %xmm4, %xmm4        # sqrt(gamma*p/rho)

        andpd   abs_mask(%rip), %xmm3  # |u|
        addsd   %xmm4, %xmm3        # |u| + sqrt(gamma*p/rho)
        divsd   %xmm15, %xmm3       # rate = .../dx

        maxsd   %xmm3, %xmm13       # maxrate = max(maxrate, rate)

        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm13
        je      .Lzero

        movsd   %xmm14, %xmm0
        divsd   %xmm13, %xmm0
        ret

.Lzero:
        movsd   dbl_max(%rip), %xmm0
        ret

        .size spark_cfldt, .-spark_cfldt
