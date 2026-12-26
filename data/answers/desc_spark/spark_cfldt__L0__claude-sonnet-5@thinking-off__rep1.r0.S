# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# n   -> rdi
# q   -> rsi
# dx  -> xmm0
# cfl -> xmm1
#
# enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 };
#
# double inv = 1.0 / dx, maxrate = 0.0;
# for (i = 0; i < n; i++) {
#   c = q + 7*i;
#   u = fabs(c[VELX]);
#   rate = (u + sqrt(c[GAMC]*c[PRES]/c[DENS])) * inv;
#   if (rate*cfl > maxrate*cfl) maxrate = rate;
# }
# return maxrate != 0.0 ? cfl/maxrate : DBL_MAX;

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # xmm1 = cfl, we need to keep it around; save to xmm3
    movsd   %xmm1, %xmm3           # xmm3 = cfl (saved)

    movsd   .LC_one(%rip), %xmm2
    divsd   %xmm0, %xmm2           # xmm2 = inv = 1.0 / dx

    xorpd   %xmm4, %xmm4           # xmm4 = maxrate = 0.0

    xorq    %rax, %rax             # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # c = q + 7*i (i in rax), each cell is 7*8=56 bytes
    leaq    (%rax,%rax,2), %rcx    # rcx = 3*i
    leaq    0(,%rcx,8), %rcx       # rcx = 24*i ... wait need 56*i, fix below

    jmp     .Lcompute

.Lcompute:
    # recompute offset properly: offset = i * 56
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    leaq    (%rsi,%rcx), %r8       # r8 = c pointer

    movsd   8(%r8), %xmm5          # c[VELX]
    movapd  %xmm5, %xmm6
    andpd   .LC_absmask(%rip), %xmm6   # xmm6 = fabs(VELX)

    movsd   40(%r8), %xmm7         # c[GAMC]
    mulsd   32(%r8), %xmm7         # * c[PRES]
    divsd   0(%r8), %xmm7          # / c[DENS]
    sqrtsd  %xmm7, %xmm7           # sqrt(...)

    addsd   %xmm6, %xmm7           # u + sqrt(...)
    mulsd   %xmm2, %xmm7           # rate = (...) * inv

    # if (rate*cfl > maxrate*cfl) maxrate = rate;
    movapd  %xmm7, %xmm8
    mulsd   %xmm3, %xmm8           # rate*cfl
    movapd  %xmm4, %xmm9
    mulsd   %xmm3, %xmm9           # maxrate*cfl

    comisd  %xmm9, %xmm8
    jbe     .Lskip
    movapd  %xmm7, %xmm4           # maxrate = rate
.Lskip:

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm4, %xmm0           # compare 0.0 vs maxrate
    jne     .Lnonzero
    jp      .Lnonzero              # unordered shouldn't happen but be safe; fallthrough treat as nonzero path check
    # maxrate == 0.0 exactly
    movsd   .LC_dblmax(%rip), %xmm0
    ret

.Lnonzero:
    movsd   %xmm3, %xmm0           # cfl
    divsd   %xmm4, %xmm0           # cfl / maxrate
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.LC_absmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.LC_one:
    .double 1.0
    .align 8
.LC_dblmax:
    .quad 0x7fefffffffffffff
