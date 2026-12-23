.section .rodata
.align 16
one: .double 1.0
half: .double 0.5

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

    # r = dt/dx
    vdivsd %xmm1, %xmm0, %xmm0        # xmm0 = r
    # -r
    vxorpd %xmm7, %xmm7, %xmm7
    vsubsd %xmm0, %xmm7, %xmm7        # xmm7 = -r
    # constants 1.0 and 0.5
    vmovsd one(%rip), %xmm8           # xmm8 = 1.0
    vmovsd half(%rip), %xmm9          # xmm9 = 0.5

    # Broadcast constants to YMM
    vbroadcastsd %xmm2, %ymm6         # ymm_c1
    vbroadcastsd %xmm3, %ymm7         # ymm_c2
    vbroadcastsd %xmm4, %ymm8         # ymm_c3
    vbroadcastsd %xmm7, %ymm9         # ymm_neg_r

.Lloop:
    # Load s0: rho0 at [rsi], vel0 at [rsi+8] (vx,vy,vz,ener)
    vmovsd (%rsi), %xmm10             # xmm_rho0
    vmovupd 8(%rsi), %ymm10           # ymm_vel0

    # Load s: rho1 at [rdx], vel1 at [rdx+8]
    vmovsd (%rdx), %xmm11             # xmm_rho1
    vmovupd 8(%rdx), %ymm11           # ymm_vel1

    # Broadcast rhos
    vbroadcastsd %xmm10, %ymm12       # ymm_rho0
    vbroadcastsd %xmm11, %ymm13       # ymm_rho1

    # u0_vec = rho0 * vel0
    vmulpd %ymm10, %ymm12, %ymm0      # ymm0 = u0_vec
    # us_vec = rho1 * vel1
    vmulpd %ymm11, %ymm13, %ymm1      # ymm1 = us_vec

    # Load fluxes: fl at [rcx], fr at [rcx+40]
    vmovupd (%rcx), %ymm2             # ymm_fl (mass, xmom, ymom, zmom)
    vmovsd 32(%rcx), %xmm12           # xmm_fl4 (energy)
    vmovupd 40(%rcx), %ymm3           # ymm_fr
    vmovsd 72(%rcx), %xmm13           # xmm_fr4

    # diff_vec = fr - fl (first 4)
    vsubpd %ymm2, %ymm3, %ymm4        # ymm4 = diff_vec

    # diff_vec = c3 * (-r * diff_vec)
    vmulpd %ymm9, %ymm4, %ymm4        # -r * diff
    vmulpd %ymm8, %ymm4, %ymm4        # c3 * (-r * diff)

    # u0_vec *= c1, us_vec *= c2
    vmulpd %ymm6, %ymm0, %ymm0
    vmulpd %ymm7, %ymm1, %ymm1

    # u_vec = c1*u0 + c2*us + c3*(-r*diff)
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm5        # ymm5 = u[1..4]

    # u[0] scalar
    vmovq %xmm2, %xmm14               # fl[0]
    vmovq %xmm3, %xmm15               # fr[0]
    vsubsd %xmm14, %xmm15, %xmm14     # diff_mass = fr0 - fl0
    vmulsd %xmm2, %xmm10, %xmm0       # c1 * rho0
    vmulsd %xmm3, %xmm11, %xmm1       # c2 * rho1
    vaddsd %xmm1, %xmm0, %xmm0        # c1*rho0 + c2*rho1
    vmulsd %xmm7, %xmm14, %xmm14      # -r * diff_mass
    vmulsd %xmm4, %xmm14, %xmm14      # c3 * (-r * diff_mass)
    vaddsd %xmm14, %xmm0, %xmm0       # u[0]

    # rho = max(u[0], smalldens)
    vmaxsd %xmm5, %xmm0, %xmm10       # xmm10 = rho

    # inv_rho = 1/rho
    vdivsd %xmm10, %xmm8, %xmm8       # xmm8 = inv_rho
    vbroadcastsd %xmm8, %ymm14

    # vel_e = u_vec * inv_rho => [vx, vy, vz, e]
    vmulpd %ymm5, %ymm14, %ymm5

    # Extract e (index 3)
    vextractf128 $1, %ymm5, %xmm11    # xmm11 = [vz, e]
    vmovq %xmm11, %xmm14              # xmm14 = vz
    vunpckhpd %xmm11, %xmm11, %xmm11  # xmm11 = e
    vmaxsd %xmm6, %xmm11, %xmm11      # e = max(e, smalle)

    # Extract vx, vy
    vextractf128 $0, %ymm5, %xmm12    # xmm12 = [vx, vy]
    vmovq %xmm12, %xmm13              # xmm13 = vx
    vunpckhpd %xmm12, %xmm12, %xmm12  # xmm12 = vy

    # ei = e - 0.5*(vx^2+vy^2+vz^2)
    vmulsd %xmm13, %xmm13, %xmm15     # vx^2
    vmulsd %xmm12, %xmm12, %xmm0      # vy^2
    vmulsd %xmm14, %xmm14, %xmm1      # vz^2
    vaddsd %xmm0, %xmm15, %xmm15
    vaddsd %xmm1, %xmm15, %xmm15
    vmulsd %xmm9, %xmm15, %xmm15      # 0.5 * sum
    vsubsd %xmm15, %xmm11, %xmm15     # ei = e - 0.5*sum
    vmaxsd %xmm6, %xmm15, %xmm15      # ei = max(ei, smalle)

    # Store results to s
    vmovsd %xmm10, (%rdx)             # rho
    vmovsd %xmm13, 8(%rdx)            # vx
    vmovsd %xmm12, 16(%rdx)           # vy
    vmovsd %xmm14, 24(%rdx)           # vz
    vmovsd %xmm11, 32(%rdx)           # e
    vmovsd %xmm15, 40(%rdx)           # ei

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
