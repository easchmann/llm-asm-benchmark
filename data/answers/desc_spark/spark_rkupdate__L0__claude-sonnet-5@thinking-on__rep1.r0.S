        .text
        .globl  spark_rkupdate
        .type   spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                      double dt, double dx, double c1, double c2, double c3,
#                      double smalldens, double smalle)
#
# Integer args: rdi = n, rsi = s0, rdx = s, rcx = flux
# FP args:      xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#               xmm5 = smalldens, xmm6 = smalle
#
# Register usage inside the loop:
#   xmm2 = c1 (const)
#   xmm3 = c2 (const)
#   xmm4 = k = c3 * (dt/dx) (const)
#   xmm5 = smalldens (const)
#   xmm6 = smalle (const)
#   xmm8 = a0 (s0 density), xmm9 = b0 (s density, input)
#   xmm10 = rho
#   xmm11 = vx, xmm14 = vy, xmm15 = vz, xmm7 = e
#   xmm0,xmm1,xmm12,xmm13 = scratch

spark_rkupdate:
        testq   %rdi, %rdi
        jle     .Ldone

        divsd   %xmm1, %xmm0           # xmm0 = r = dt/dx
        mulsd   %xmm0, %xmm4           # xmm4 = k = c3*r

.Lloop:
        # ---- v = 0 (DENS) ----
        movsd   (%rsi), %xmm8          # a0
        movsd   (%rdx), %xmm9          # b0

        movsd   40(%rcx), %xmm1        # fr0
        movsd   (%rcx), %xmm0          # fl0
        subsd   %xmm0, %xmm1           # diff0
        mulsd   %xmm4, %xmm1           # term0 = k*diff0

        movsd   %xmm8, %xmm10          # u0v0 = a0
        mulsd   %xmm2, %xmm10          # c1*a0
        movsd   %xmm9, %xmm12          # usv0 = b0
        mulsd   %xmm3, %xmm12          # c2*b0
        addsd   %xmm12, %xmm10
        subsd   %xmm1, %xmm10          # u[0]
        maxsd   %xmm5, %xmm10          # rho = max(u0, smalldens)

        # ---- v = 1 (VELX) ----
        movsd   8(%rsi), %xmm12        # a1
        mulsd   %xmm8, %xmm12          # a0*a1
        movsd   8(%rdx), %xmm13        # b1
        mulsd   %xmm9, %xmm13          # b0*b1
        movsd   48(%rcx), %xmm1        # fr1
        movsd   8(%rcx), %xmm0         # fl1
        subsd   %xmm0, %xmm1
        mulsd   %xmm4, %xmm1
        mulsd   %xmm2, %xmm12
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm1, %xmm12          # u[1]
        movsd   %xmm12, %xmm11
        divsd   %xmm10, %xmm11         # vx

        # ---- v = 2 (VELY) ----
        movsd   16(%rsi), %xmm12       # a2
        mulsd   %xmm8, %xmm12
        movsd   16(%rdx), %xmm13       # b2
        mulsd   %xmm9, %xmm13
        movsd   56(%rcx), %xmm1        # fr2
        movsd   16(%rcx), %xmm0        # fl2
        subsd   %xmm0, %xmm1
        mulsd   %xmm4, %xmm1
        mulsd   %xmm2, %xmm12
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm1, %xmm12          # u[2]
        movsd   %xmm12, %xmm14
        divsd   %xmm10, %xmm14         # vy

        # ---- v = 3 (VELZ) ----
        movsd   24(%rsi), %xmm12       # a3
        mulsd   %xmm8, %xmm12
        movsd   24(%rdx), %xmm13       # b3
        mulsd   %xmm9, %xmm13
        movsd   64(%rcx), %xmm1        # fr3
        movsd   24(%rcx), %xmm0        # fl3
        subsd   %xmm0, %xmm1
        mulsd   %xmm4, %xmm1
        mulsd   %xmm2, %xmm12
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm1, %xmm12          # u[3]
        movsd   %xmm12, %xmm15
        divsd   %xmm10, %xmm15         # vz

        # ---- v = 4 (ENER) ----
        movsd   32(%rsi), %xmm12       # a4
        mulsd   %xmm8, %xmm12
        movsd   32(%rdx), %xmm13       # b4
        mulsd   %xmm9, %xmm13
        movsd   72(%rcx), %xmm1        # fr4
        movsd   32(%rcx), %xmm0        # fl4
        subsd   %xmm0, %xmm1
        mulsd   %xmm4, %xmm1
        mulsd   %xmm2, %xmm12
        mulsd   %xmm3, %xmm13
        addsd   %xmm13, %xmm12
        subsd   %xmm1, %xmm12          # u[4]
        movsd   %xmm12, %xmm7
        divsd   %xmm10, %xmm7          # e (pre-clamp)
        maxsd   %xmm6, %xmm7           # e = max(e, smalle)

        # ---- internal energy ----
        movsd   %xmm11, %xmm13
        mulsd   %xmm11, %xmm13         # vx*vx
        movsd   %xmm14, %xmm0
        mulsd   %xmm14, %xmm0          # vy*vy
        addsd   %xmm0, %xmm13
        movsd   %xmm15, %xmm0
        mulsd   %xmm15, %xmm0          # vz*vz
        addsd   %xmm0, %xmm13
        mulsd   half(%rip), %xmm13     # 0.5 * (vx^2+vy^2+vz^2)
        movsd   %xmm7, %xmm0
        subsd   %xmm13, %xmm0          # ei = e - 0.5*sum
        maxsd   %xmm6, %xmm0           # eint = max(ei, smalle)

        # ---- store results ----
        movsd   %xmm10, (%rdx)
        movsd   %xmm11, 8(%rdx)
        movsd   %xmm14, 16(%rdx)
        movsd   %xmm15, 24(%rdx)
        movsd   %xmm7, 32(%rdx)
        movsd   %xmm0, 40(%rdx)

        addq    $48, %rsi
        addq    $48, %rdx
        addq    $40, %rcx
        decq    %rdi
        jnz     .Lloop

.Ldone:
        ret

        .size   spark_rkupdate, .-spark_rkupdate

        .section .rodata
        .align 8
half:
        .double 0.5
