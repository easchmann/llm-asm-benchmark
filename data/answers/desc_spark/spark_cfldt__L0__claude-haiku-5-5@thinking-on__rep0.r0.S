    .text
    .globl spark_cfldt
    .type  spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
#   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
#
# Cell layout (byte offsets within each 7-double cell):
#   DENS = 0, VELX = 8, VELY = 16, VELZ = 24, PRES = 32, GAMC = 40, RHOE = 48

spark_cfldt:
    test    %rdi, %rdi
    jle     .Lmax                   # n <= 0: maxrate stays 0 -> DBL_MAX

    movabs  $0x3FF0000000000000, %rax   # 1.0
    movq    %rax, %xmm2
    divsd   %xmm0, %xmm2            # xmm2 = inv = 1.0 / dx

    movabs  $0x7FFFFFFFFFFFFFFF, %rax   # absolute-value mask
    movq    %rax, %xmm4

    xorpd   %xmm3, %xmm3            # xmm3 = maxrate = 0.0
    xorpd   %xmm9, %xmm9            # xmm9 = 0.0 (for final test)

    xor     %eax, %eax              # rax = i = 0

.Lloop:
    imul    $7, %rax, %rcx          # rcx = 7*i
    leaq    (%rsi,%rcx,8), %rdx     # rdx = &q[7*i]

    movsd   8(%rdx), %xmm5          # VELX
    andpd   %xmm4, %xmm5            # xmm5 = u = |VELX|

    movsd   40(%rdx), %xmm6         # GAMC
    mulsd   32(%rdx), %xmm6         # gamma * PRES
    divsd   (%rdx), %xmm6           # / DENS
    sqrtsd  %xmm6, %xmm6            # sqrt(gamma*p/rho)
    addsd   %xmm5, %xmm6            # u + sqrt(...)
    mulsd   %xmm2, %xmm6            # rate = (...) * inv

    movapd  %xmm6, %xmm7
    mulsd   %xmm1, %xmm7            # xmm7 = rate * cfl
    movapd  %xmm3, %xmm8
    mulsd   %xmm1, %xmm8            # xmm8 = maxrate * cfl

    ucomisd %xmm8, %xmm7            # rate*cfl vs maxrate*cfl
    jbe     .Lskip                  # not strictly greater (or unordered): skip
    movapd  %xmm6, %xmm3            # maxrate = rate

.Lskip:
    inc     %rax
    cmp     %rdi, %rax
    jb      .Lloop

    # return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
    ucomisd %xmm9, %xmm3
    je      .Lmax                   # maxrate == 0.0 (maxrate is never NaN)

    movapd  %xmm1, %xmm0
    divsd   %xmm3, %xmm0            # cfl / maxrate
    ret

.Lmax:
    movabs  $0x7FEFFFFFFFFFFFFF, %rax  # DBL_MAX
    movq    %rax, %xmm0
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .note.GNU-stack,"",@progbits
