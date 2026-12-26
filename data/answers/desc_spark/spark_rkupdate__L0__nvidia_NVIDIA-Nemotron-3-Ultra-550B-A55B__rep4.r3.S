.section .rodata
.align 16
.Lone:  .double 1.0
.Lhalf: .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # RDI = n (long)
    # RSI = s0 (const double*)
    # RDX = s (double*)
    # RCX = flux (const double*)
    # XMM0 = dt
    # XMM1 = dx
    # XMM2 = c1
    # XMM3 = c2
    # XMM4 = c3
    # XMM5 = smalldens
    # XMM6 = smalle

    testq %rdi, %rdi
    jz .Lreturn

    # r = dt/dx, -r
    vdivsd %xmm1, %xmm0, %xmm0        # xmm0 = r
    vxorpd %xmm1, %xmm1, %xmm1
    vsubsd %xmm0, %xmm1, %xmm1        # xmm1 = -r

    # Load 1.0 and 0.5 into xmm7 and xmm0 (xmm0 no longer needed for r)
    vmovsd .Lone(%rip), %xmm7         # xmm7 = 1.0
    vmovsd .Lhalf(%rip), %xmm0        # xmm0 = 0.5

    # Now constants in xmm0..xmm7:
    # xmm0 = 0.5, xmm1 = -r, xmm2 = c1, xmm3 = c2, xmm4 = c3, xmm5 = smalldens, xmm6 = smalle, xmm7 = 1.0
    # Broadcast to YMM registers for vector use (ymm0..ymm7)
    vbroadcastsd %xmm0, %ymm0         # ymm0 = 0.5
    vbroadcastsd %xmm1, %ymm1         # ymm1 = -r
    vbroadcastsd %xmm2, %ymm2         # ymm2 = c1
    vbroadcastsd %xmm3, %ymm3         # ymm3 = c2
    vbroadcastsd %xmm4, %ymm4         # ymm4 = c3
    vbroadcastsd %xmm5, %ymm5         # ymm5 = smalldens
    vbroadcastsd %xmm6, %ymm6         # ymm6 = smalle
    vbroadcastsd %xmm7, %ymm7         # ymm7 = 1.0

.Lloop:
    # Load s0: rho0 at [rsi], vel0 at [rsi+8] (vx,vy,vz,ener)
    vmovsd (%rsi), %xmm8              # xmm8 = rho0
    vmovupd 8(%rsi), %ymm8            # ymm8 = vel0 (vx,vy,vz,ener)

    # Load s: rho1 at [rdx], vel1 at [rdx+8]
    vmovsd (%rdx), %xmm9              # xmm9 = rho1
    vmovupd 8(%rdx), %ymm9            # ymm9 = vel1

    # Load fluxes: fl at [rcx], fr at [rcx+40]
    vmovsd (%rcx), %xmm10             # xmm10 = fl0 (mass)
    vmovupd 8(%rcx), %ymm10           # ymm10 = fl[1..4] (xmom, ymom, zmom, energy)
    vmovsd 40(%rcx), %xmm11           # xmm11 = fr0 (mass)
    vmovupd 48(%rcx), %ymm11          # ymm11 = fr[1..4]

    # Broadcast rhos to YMM for vector mul
    vbroadcastsd %xmm8, %ymm12        # ymm12 = rho0
    vbroadcastsd %xmm9, %ymm13        # ymm13 = rho1

    # u0_vec = rho0 * vel0
    vmulpd %ymm12, %ymm8, %ymm8       # ymm8 = u0_vec
    # us_vec = rho1 * vel1
    vmulpd %ymm13, %ymm9, %ymm9       # ymm9 = us_vec

    # diff_vec = fr[1..4] - fl[1..4]
    vsubpd %ymm10, %ymm11, %ymm10     # ymm10 = diff_vec

    # diff_vec = c3 * (-r * diff_vec)
    vmulpd %ymm1, %ymm10, %ymm10      # -r * diff
    vmulpd %ymm4, %ymm10, %ymm10      # c3 * (-r * diff)

    # u0_vec *= c1, us_vec *= c2
    vmulpd %ymm2, %ymm8, %ymm8        # c1 * u0_vec
    vmulpd %ymm3, %ymm9, %ymm9        # c2 * us_vec

    # u_vec = c1*u0 + c2*us + c3*(-r*diff)
    vaddpd %ymm9, %ymm8, %ymm8        # ymm8 = c1*u0 + c2*us
    vaddpd %ymm10, %ymm8, %ymm8       # ymm8 = u[1..4]

    # Scalar u[0] computation using preserved xmm8, xmm9, xmm10, xmm11
    # u0 = c1*rho0 + c2*rho1 + c3*(-r*(fr0 - fl0))
    vmulsd %xmm2, %xmm8, %xmm12       # c1 * rho0
    vmulsd %xmm3, %xmm9, %xmm13       # c2 * rho1
    vaddsd %xmm13, %xmm12, %xmm12     # c1*rho0 + c2*rho1
    vsubsd %xmm10, %xmm11, %xmm13     # fr0 - fl0
    vmulsd %xmm1, %xmm13, %xmm13      # -r * (fr0 - fl0)
    vmulsd %xmm4, %xmm13, %xmm13      # c3 * (-r * (fr0 - fl0))
    vaddsd %xmm13, %xmm12, %xmm12     # u[0] in xmm12

    # rho = max(u[0], smalldens)
    vmaxsd %xmm5, %xmm12, %xmm8       # xmm8 = rho
    vmovsd %xmm8, (%rdx)              # store rho

    # inv_rho = 1/rho
    vdivsd %xmm8, %xmm7, %xmm9        # xmm9 = inv_rho (xmm7 = 1.0)
    vbroadcastsd %xmm9, %ymm9         # ymm9 = inv_rho

    # vel_e = u[1..4] * inv_rho => [vx, vy, vz, e]
    vmulpd %ymm8, %ymm9, %ymm8        # ymm8 = [vx, vy, vz, e]

    # Extract components
    vextractf128 $1, %ymm8, %xmm10    # xmm10 = [vz, e]
    vmovq %xmm10, %xmm11              # xmm11 = vz
    vunpckhpd %xmm10, %xmm10, %xmm10  # xmm10 = e
    vmaxsd %xmm6, %xmm10, %xmm10      # e = max(e, smalle)

    vextractf128 $0, %ymm8, %xmm8     # xmm8 = [vx, vy]
    vmovq %xmm8, %xmm12               # xmm12 = vx
    vunpckhpd %xmm8, %xmm8, %xmm8     # xmm8 = vy

    # Compute ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    vmulsd %xmm12, %xmm12, %xmm13     # vx^2
    vmulsd %xmm8, %xmm8, %xmm14       # vy^2
    vmulsd %xmm11, %xmm11, %xmm15     # vz^2
    vaddsd %xmm14, %xmm13, %xmm13
    vaddsd %xmm15, %xmm13, %xmm13
    vmulsd %xmm0, %xmm13, %xmm13      # 0.5 * sum (xmm0 = 0.5)
    vsubsd %xmm13, %xmm10, %xmm13     # ei = e - 0.5*sum
    vmaxsd %xmm6, %xmm13, %xmm13      # ei = max(ei, smalle)

    # Store results to s
    vmovsd %xmm12, 8(%rdx)    # vx
    vmovsd %xmm8,  16(%rdx)   # vy
    vmovsd %xmm11, 24(%rdx)   # vz
    vmovsd %xmm10, 32(%rdx)   # e
    vmovsd %xmm13, 40(%rdx)   # ei

    # Advance pointers
    addq $48, %rsi
    addq $48, %rdx
    addq $40, %rcx
    decq %rdi
    jnz .Lloop

.Lreturn:
    vzeroupper
    ret
.size spark_rkupdate, .-spark_rkupdate

.section .note.GNU-stack,"",@progbits
