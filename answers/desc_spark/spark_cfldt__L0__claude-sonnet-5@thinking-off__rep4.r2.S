# double spark_cfldt(long n, const double *q, double dx, double cfl)
#
# Arguments (SysV AMD64):
#   rdi = n
#   rsi = q
#   xmm0 = dx
#   xmm1 = cfl
#
# enum DENS=0 VELX=1 VELY=2 VELZ=3 PRES=4 GAMC=5 RHOE=6
#
# inv = 1.0 / dx
# maxrate = 0.0
# loop i from 0 to n-1:
#   c = q + 7*i
#   u = fabs(c[VELX])
#   rate = (u + sqrt(c[GAMC]*c[PRES]/c[DENS])) * inv
#   update maxrate to rate when rate is larger
# return cfl/maxrate, or DBL_MAX if maxrate is zero

    .text
    .globl spark_cfldt
    .type spark_cfldt,@function
spark_cfldt:
    movsd   %xmm1, %xmm3
    movsd   .Lone(%rip), %xmm2
    divsd   %xmm0, %xmm2

    xorpd   %xmm4, %xmm4

    xorq    %rax, %rax
    testq   %rdi, %rdi
    jle     .Ldone

.Lloop:
    movq    %rax, %rcx
    imulq   $56, %rcx, %rcx
    addq    %rsi, %rcx

    movsd   8(%rcx), %xmm5
    andpd   .Labsmask(%rip), %xmm5

    movsd   40(%rcx), %xmm6
    mulsd   32(%rcx), %xmm6
    divsd   0(%rcx), %xmm6
    sqrtsd  %xmm6, %xmm6

    addsd   %xmm5, %xmm6
    mulsd   %xmm2, %xmm6

    comisd  %xmm4, %xmm6
    jbe     .Lskip
    movsd   %xmm6, %xmm4
.Lskip:

    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lloop

.Ldone:
    xorpd   %xmm0, %xmm0
    ucomisd %xmm4, %xmm0
    jne     .Lnonzero
    jp      .Lnonzero
    movsd   .Ldblmax(%rip), %xmm0
    ret
.Lnonzero:
    movsd   %xmm3, %xmm0
    divsd   %xmm4, %xmm0
    ret

    .size spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Lone:
    .double 1.0
    .align 8
.Ldblmax:
    .quad 0x7fefffffffffffff
