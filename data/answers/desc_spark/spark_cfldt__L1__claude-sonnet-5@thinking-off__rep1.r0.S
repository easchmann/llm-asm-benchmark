# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# n     -> rdi
# q     -> rsi
# dx    -> xmm0
# cfl   -> xmm1
#
# Layout per cell (7 doubles): rho, u, v, w, p, gamma, eint
#
# rate = (|u| + sqrt(gamma*p/rho)) * (1/dx)
# maxrate = max over cells
# return cfl/maxrate if maxrate != 0 else DBL_MAX

    .text
    .globl spark_cfldt
    .type spark_cfldt,@function
spark_cfldt:
    # Save dx and cfl (they are in xmm0, xmm1) - compute invdx = 1/dx
    movsd   %xmm0, %xmm8        # xmm8 = dx
    movsd   %xmm1, %xmm9        # xmm9 = cfl

    movsd   .Lone(%rip), %xmm2
    divsd   %xmm8, %xmm2        # xmm2 = 1/dx
    movsd   %xmm2, %xmm10       # xmm10 = invdx

    xorpd   %xmm11, %xmm11      # xmm11 = maxrate = 0.0
    movsd   .Labsmask(%rip), %xmm12  # abs mask for doubles

    xorq    %rax, %rax          # i = 0
    testq   %rdi, %rdi
    jle     .Ldone_loop

.Lloop:
    # cell base = rsi + 7*i*8 = rsi + 56*i
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%rsi, %rcx), %rdx

    movsd   0(%rdx), %xmm1       # rho
    movsd   8(%rdx), %xmm2       # u
    movsd   32(%rdx), %xmm3      # p
    movsd   40(%rdx), %xmm4      # gamma

    # compute gamma*p/rho
    mulsd   %xmm3, %xmm4         # xmm4 = gamma*p
    divsd   %xmm1, %xmm4         # xmm4 = gamma*p/rho
    sqrtsd  %xmm4, %xmm4         # sqrt(...)

    # |u|
    andpd   %xmm12, %xmm2        # abs(u)

    addsd   %xmm4, %xmm2         # |u| + sqrt(...)
    mulsd   %xmm10, %xmm2        # * invdx -> rate

    maxsd   %xmm2, %xmm11        # maxrate = max(maxrate, rate)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone_loop:
    # if maxrate != 0: return cfl/maxrate else DBL_MAX
    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm11
    je      .Lzero

    movsd   %xmm9, %xmm0
    divsd   %xmm11, %xmm0
    ret

.Lzero:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Lone:
    .quad 0x3ff0000000000000   # 1.0
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Ldblmax:
    .quad 0x7fefffffffffffff   # DBL_MAX
