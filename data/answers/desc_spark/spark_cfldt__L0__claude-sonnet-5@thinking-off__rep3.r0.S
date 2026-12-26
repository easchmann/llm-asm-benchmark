# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
#
# enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 };
#
# inv = 1.0 / dx
# maxrate = 0.0
# for i in 0..n-1:
#   c = q + 7*i
#   u = fabs(c[VELX])
#   rate = (u + sqrt(c[GAMC]*c[PRES]/c[DENS])) * inv
#   if rate*cfl > maxrate*cfl: maxrate = rate
# return maxrate != 0.0 ? cfl/maxrate : DBL_MAX

    .text
    .globl spark_cfldt
    .type spark_cfldt, @function
spark_cfldt:
    # rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
    testq   %rdi, %rdi
    jle     .Lempty

    movsd   %xmm1, 8(%rsp)        # scratch not needed; keep cfl in xmm1 throughout loop? we'll save it
    # Save cfl into xmm8 (preserved across loop, no calls)
    movaps  %xmm1, %xmm8

    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2          # xmm2 = inv = 1.0/dx

    xorpd   %xmm3, %xmm3          # xmm3 = maxrate = 0.0

    movq    %rdi, %rcx            # counter
    xorq    %rax, %rax            # index i = 0

.Lloop:
    # c = rsi + 7*8*i = rsi + 56*i
    movq    %rax, %rdx
    imulq   $56, %rdx, %rdx
    leaq    (%rsi, %rdx), %rdx

    movsd   8(%rdx), %xmm4         # VELX
    movsd   %xmm4, %xmm5
    xorpd   .Lsignmask(%rip), %xmm5  # negated? use abs instead:
    # compute abs via andpd
    movsd   8(%rdx), %xmm4
    andpd   .Labsmask(%rip), %xmm4   # xmm4 = |VELX| = u

    movsd   20*0(%rdx), %xmm5      # dummy to avoid confusion; will overwrite
    movsd   32(%rdx), %xmm5        # PRES
    movsd   40(%rdx), %xmm6        # GAMC
    mulsd   %xmm6, %xmm5           # GAMC*PRES
    movsd   0(%rdx), %xmm6         # DENS
    divsd   %xmm6, %xmm5           # GAMC*PRES/DENS
    sqrtsd  %xmm5, %xmm5           # sqrt(...)

    addsd   %xmm5, %xmm4           # u + sqrt(...)
    mulsd   %xmm2, %xmm4           # rate = (...) * inv

    # if rate*cfl > maxrate*cfl: maxrate = rate
    movsd   %xmm4, %xmm6
    mulsd   %xmm8, %xmm6           # rate*cfl
    movsd   %xmm3, %xmm7
    mulsd   %xmm8, %xmm7           # maxrate*cfl
    comisd  %xmm7, %xmm6
    jbe     .Lskip
    movsd   %xmm4, %xmm3           # maxrate = rate
.Lskip:
    incq    %rax
    decq    %rcx
    jnz     .Lloop

    xorpd   %xmm0, %xmm0
    ucomisd %xmm0, %xmm3
    jne     .Lnonzero

    movsd   .Ldblmax(%rip), %xmm0
    ret

.Lnonzero:
    movsd   %xmm8, %xmm0
    divsd   %xmm3, %xmm0
    ret

.Lempty:
    movsd   .Ldblmax(%rip), %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lsignmask:
    .quad   0x8000000000000000
    .quad   0x8000000000000000
    .align 8
.Lone:
    .double 1.0
.Ldblmax:
    .quad   0x7fefffffffffffff
