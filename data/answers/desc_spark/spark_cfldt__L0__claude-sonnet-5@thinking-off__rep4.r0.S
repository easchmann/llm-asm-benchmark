# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = q
#   xmm0 = dx
#   xmm1 = cfl
#
# enum { DENS=0, VELX=1, VELY=2, VELZ=3, PRES=4, GAMC=5, RHOE=6 }
#
# inv = 1.0 / dx
# maxrate = 0.0
# for i in [0, n):
#   c = q + 7*i
#   u = fabs(c[VELX])
#   rate = (u + sqrt(c[GAMC]*c[PRES]/c[DENS])) * inv
#   if (rate*cfl > maxrate*cfl)    // cfl > 0, so equivalent to rate > maxrate
#       maxrate = rate
# return maxrate != 0.0 ? cfl/maxrate : DBL_MAX

    .text
    .globl spark_cfldt
    .type spark_cfldt,@function
spark_cfldt:
    # Save cfl (xmm1) into xmm3 permanently, compute inv in xmm2
    movsd   %xmm1, %xmm3         # xmm3 = cfl (saved)
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2         # xmm2 = inv = 1.0/dx

    xorpd   %xmm4, %xmm4         # xmm4 = maxrate = 0.0

    xorq    %rax, %rax           # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    # c = q + 7*i*8 bytes = q + 56*i
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rsi, %rcx           # rcx = c pointer

    movsd   8(%rcx), %xmm5       # VELX
    movapd  %xmm5, %xmm6
    xorpd   .Lsignmask(%rip), %xmm6   # not used; use andpd for abs instead
    movsd   8(%rcx), %xmm5       # reload VELX
    andpd   .Labsmask(%rip), %xmm5    # xmm5 = fabs(VELX)

    movsd   40(%rcx), %xmm6      # GAMC
    mulsd   32(%rcx), %xmm6      # GAMC*PRES
    divsd   0(%rcx), %xmm6       # GAMC*PRES/DENS
    sqrtsd  %xmm6, %xmm6         # sqrt(...)

    addsd   %xmm5, %xmm6         # u + sqrt(...)
    mulsd   %xmm2, %xmm6         # rate = (...) * inv

    # if (rate > maxrate) maxrate = rate   (since cfl > 0)
    comisd  %xmm4, %xmm6
    jbe     .Lskip
    movsd   %xmm6, %xmm4
.Lskip:

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    # if maxrate != 0.0: return cfl/maxrate else DBL_MAX
    xorpd   %xmm0, %xmm0
    ucomisd %xmm4, %xmm0
    jne     .Lnonzero
    jp      .Lnonzero
    # maxrate == 0.0
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Lnonzero:
    movsd   %xmm3, %xmm0         # xmm0 = cfl
    divsd   %xmm4, %xmm0         # cfl / maxrate
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 16
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000
    .align 8
.Lone:
    .double 1.0
    .align 8
.Ldblmax:
    .quad 0x7fefffffffffffff
