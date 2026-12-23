.section .rodata
.align 16
.Lone: .double 1.0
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

    # Preserve constants in high XMM registers
    vmovsd %xmm2, %xmm8    # c1
    vmovsd %xmm3, %xmm9    # c2
    vmovsd %xmm4, %xmm10   # c3
    vmovsd %xmm1, %xmm11   # -r
    vmovsd %xmm5, %xmm12   # smalldens
    vmovsd %xmm6, %xmm13   # smalle

    # Load 1.0 and 0.5
    vmovsd .Lone(%rip), %xmm15
    vmovsd .Lhalf(%rip), %xmm14

    # Broadcast constants to YMM for vector operations
    vbroadcastsd %xmm8, %ymm8     # ymm_c1
    vbroadcastsd %xmm9, %ymm9     # ymm_c2
    vbroadcastsd %xmm10, %ymm10   # ymm_c3
    vbroadcastsd %xmm11, %ymm11   # ymm_neg_r
    vbroadcastsd %xmm14, %ymm14   # ymm_half

.Lloop:
    # Load s0: rho0 at [rsi], vel0 at [rsi+8] (vx,vy,vz,ener)
    vmovsd (%rsi), %xmm0          # rho0
    vmovupd 8(%rsi), %ymm0        # vel0

    # Load s: rho1 at [rdx], vel1 at [rdx+8]
    vmovsd (%rdx), %xmm1          # rho1
    vmovupd 8(%rdx), %ymm1        # vel1

    # Broadcast rhos
    vbroadcastsd %xmm0, %ymm2     # ymm_rho0
    vbroadcastsd %xmm1, %ymm3     # ymm_rho1

    # u0_vec = rho0 * vel0
    vmulpd %ymm0, %ymm2, %ymm4    # ymm4 = u0_vec
    # us_vec = rho1 * vel1
    vmulpd %ymm1, %ymm3, %ymm5    # ymm5 = us_vec

    # Load fluxes: fl at [rcx], fr at [rcx+40]
    vmovsd (%rcx), %xmm2          # fl0 (mass)
    vmovupd 8(%rcx), %ymm6        # fl[1..4] (xmom, ymom, zmom, energy)
    vmovsd 40(%rcx), %xmm3        # fr0 (mass)
    vmovupd 48(%rcx), %ymm7       # fr[1..4]

    # diff_vec = fr[1..4] - fl[1..4]
    vsubpd %ymm6, %ymm7, %ymm6    # ymm6 = diff_vec

    # diff_vec = c3 * (-r * diff_vec)
    vmulpd %ymm11, %ymm6, %ymm6   # -r * diff
    vmulpd %ymm10, %ymm6, %ymm6   # c3 * (-r * diff)

    # u0_vec *= c1, us_vec *= c2
    vmulpd %ymm8, %ymm4, %ymm4    # c1 * u0_vec
    vmulpd %ymm9, %ymm5, %ymm5    # c2 * us_vec

    # u_vec = c1*u0 + c2*us + c3*(-r*diff)
    vaddpd %ymm5, %ymm4, %ymm4    # ymm4 = c1*u0 + c2*us
    vaddpd %ymm6, %ymm4, %ymm4    # ymm4 = u[1..4]

    # Scalar u[0] computation
    # u0 = c1*rho0 + c2*rho1 + c3*(-r*(fr0 - fl0))
    vmulsd %xmm8, %xmm0, %xmm4    # c1 * rho0
    vmulsd %xmm9, %xmm1, %xmm5    # c2 * rho1
    vaddsd %xmm5, %xmm4, %xmm4    # c1*rho0 + c2*rho1
    vsubsd %xmm2, %xmm3, %xmm5    # fr0 - fl0
    vmulsd %xmm11, %xmm5, %xmm5   # -r * (fr0 - fl0)
    vmulsd %xmm10, %xmm5, %xmm5   # c3 * (-r * (fr0 - fl0))
    vaddsd %xmm5, %xmm4, %xmm4    # u[0] in xmm4

    # rho = max(u[0], smalldens)
    vmaxsd %xmm12, %xmm4, %xmm0   # xmm0 = rho
    vmovsd %xmm0, (%rdx)          # store rho

    # inv_rho = 1/rho
    vdivsd %xmm0, %xmm15, %xmm1   # xmm1 = inv_rho (xmm15 = 1.0)
    vbroadcastsd %xmm1, %ymm0     # ymm0 = inv_rho

    # vel_e = u[1..4] * inv_rho => [vx, vy, vz, e]
    vmulpd %ymm4, %ymm0, %ymm4    # ymm4 = [vx, vy, vz, e]

    # Extract e (index 3)
    vextractf128 $1, %ymm4, %xmm2   # xmm2 = [vz, e]
    vmovq %xmm2, %xmm3              # xmm3 = vz
    vunpckhpd %xmm2, %xmm2, %xmm2   # xmm2 = e
    vmaxsd %xmm13, %xmm2, %xmm2     # e = max(e, smalle)

    # Extract vx, vy
    vextractf128 $0, %ymm4, %xmm4   # xmm4 = [vx, vy]
    vmovq %xmm4, %xmm5              # xmm5 = vx
    vunpckhpd %xmm4, %xmm4, %xmm4   # xmm4 = vy

    # Compute ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    vmulsd %xmm5, %xmm5, %xmm6      # vx^2
    vmulsd %xmm4, %xmm4, %xmm7      # vy^2
    vmulsd %xmm3, %xmm3, %xmm0      # vz^2
    vaddsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm0, %xmm6, %xmm6
    vmulsd %xmm14, %xmm6, %xmm6     # 0.5 * sum
    vsubsd %xmm6, %xmm2, %xmm6      # ei = e - 0.5*sum
    vmaxsd %xmm13, %xmm6, %xmm6     # ei = max(ei, smalle)

    # Store results to s
    vmovsd %xmm5, 8(%rdx)   # vx
    vmovsd %xmm4, 16(%rdx)  # vy
    vmovsd %xmm3, 24(%rdx)  # vz
    vmovsd %xmm2, 32(%rdx)  # e
    vmovsd %xmm6, 40(%rdx)  # ei

    # Advance pointers
    addq $48, %rsi
    addq $48, %rdx
    addq $40, %rcx
    decq %rdi
    jnz .Lloop

.Lreturn:
    ret
.size spark_rkupdate, .-spark_rkupdate

.section .note.GNU-stack,"",@progbits
