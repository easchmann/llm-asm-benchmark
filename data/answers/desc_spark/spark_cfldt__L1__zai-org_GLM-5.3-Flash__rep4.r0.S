    .text
    .globl  spark_cfldt
    .type   spark_cfldt, @function

# double spark_cfldt(long n, const double *q, double dx, double cfl)
# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
spark_cfldt:
    # end pointer = q + 56*n
    imul    rcx, rdi, 56
    add     rcx, rsi

    vmovapd xmm8, xmm0                 # xmm8 = dx
    vmovapd xmm9, xmm1                 # xmm9 = cfl
    vxorpd  xmm10, xmm10, xmm10        # xmm10 = maxspeed = 0

.Lloop:
    vmovsd  xmm0, [rsi]                # rho  = q[7i+0]
    vmovsd  xmm1, [rsi+32]             # p    = q[7i+4]
    vmovsd  xmm2, [rsi+40]             # gamma= q[7i+5]
    vmulsd  xmm1, xmm1, xmm2           # gamma * p
    vdivsd  xmm1, xmm1, xmm0           # gamma * p / rho
    vsqrtsd xmm1, xmm1, xmm1           # sound speed

    vmovsd  xmm0, [rsi+8]              # ux   = q[7i+1]
    vandpd  xmm0, xmm0, .Labs(%rip)    # |ux|
    vaddsd  xmm0, xmm0, xmm1           # |ux| + cs

    vmaxsd  xmm10, xmm10, xmm0         # maxspeed = max(maxspeed, speed)

    add     rsi, 56
    cmp     rsi, rcx
    jne     .Lloop

    # maxrate = maxspeed / dx   (dx > 0)
    vdivsd  xmm10, xmm10, xmm8

    # if maxrate == 0 -> return DBL_MAX
    vxorpd  xmm0, xmm0, xmm0
    vucomisd xmm10, xmm0
    jne     .Lnonzero
    vmovsd  xmm0, .Ldblmax(%rip)
    ret

.Lnonzero:
    vdivsd  xmm0, xmm9, xmm10          # cfl / maxrate
    ret

    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff           # |x| mask for a double
.Ldblmax:
    .quad 0x7fefffffffffffff           # DBL_MAX
