        .section .rodata
        .align 16
.LC_absmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
.LC_one:
        .quad 0x3ff0000000000000
.LC_dblmax:
        .quad 0x7fefffffffffffff

        .section .text
        .globl spark_cfldt
        .type spark_cfldt, @function
spark_cfldt:
        .cfi_startproc
        # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
        movapd  %xmm0, %xmm14          # save dx
        movapd  %xmm1, %xmm15          # save cfl

        movsd   .LC_one(%rip), %xmm0
        divsd   %xmm14, %xmm0          # xmm0 = 1.0 / dx
        movapd  %xmm0, %xmm14          # xmm14 = lambda = 1/dx

        xorpd   %xmm13, %xmm13         # Rmax = 0.0

        xorq    %rax, %rax             # i = 0
.Lloop:
        cmpq    %rdi, %rax              # rax - rdi
        jge     .Ldone                  # if i >= n -> done

        movq    %rax, %rdx
        imulq   $56, %rdx               # byte offset = i * 7 * 8
        addq    %rsi, %rdx              # rdx -> &q[7*i]

        movsd   (%rdx), %xmm0           # rho
        movsd   8(%rdx), %xmm1          # u
        movsd   32(%rdx), %xmm2         # pressure
        movsd   40(%rdx), %xmm3         # gamma

        mulsd   %xmm3, %xmm2            # gamma * p
        divsd   %xmm0, %xmm2            # a2 = gamma * p / rho
        sqrtsd  %xmm2, %xmm2            # sqrt(a2)

        andpd   .LC_absmask(%rip), %xmm1   # |u|
        addsd   %xmm2, %xmm1            # s = |u| + sqrt(a2)

        mulsd   %xmm14, %xmm1           # R = s * lambda

        maxsd   %xmm1, %xmm13           # Rmax = max(Rmax, R)

        incq    %rax
        jmp     .Lloop

.Ldone:
        xorpd   %xmm0, %xmm0
        ucomisd %xmm0, %xmm13
        je      .Lzero

        movapd  %xmm15, %xmm0
        divsd   %xmm13, %xmm0
        ret

.Lzero:
        movsd   .LC_dblmax(%rip), %xmm0
        ret
        .cfi_endproc
        .size spark_cfldt, .-spark_cfldt
