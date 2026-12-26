.section .rodata
.align 16
const_half:
    .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # Save callee-saved XMM registers (XMM8-XMM15) using unaligned moves
    subq    $128, %rsp
    vmovups %xmm8,  0(%rsp)
    vmovups %xmm9, 16(%rsp)
    vmovups %xmm10, 32(%rsp)
    vmovups %xmm11, 48(%rsp)
    vmovups %xmm12, 64(%rsp)
    vmovups %xmm13, 80(%rsp)
    vmovups %xmm14, 96(%rsp)
    vmovups %xmm15, 112(%rsp)

    # Arguments:
    # RDI = n
    # RSI = s0
    # RDX = s
    # RCX = flux
    # XMM0 = dt
    # XMM1 = dx
    # XMM2 = c1
    # XMM3 = c2
    # XMM4 = c3
    # XMM5 = smalldens
    # XMM6 = smalle

    # Compute factor = -c3 * dt / dx  (store in XMM10)
    vmulsd  %xmm4, %xmm0, %xmm10      # c3 * dt
    vdivsd  %xmm1, %xmm10, %xmm10     # c3*dt/dx
    vxorpd  %xmm11, %xmm11, %xmm11    # zero
    vsubsd  %xmm10, %xmm11, %xmm10    # -c3*dt/dx

    # Move constants to callee-saved XMM registers
    vmovapd %xmm2, %xmm11             # c1
    vmovapd %xmm3, %xmm12             # c2
    vmovapd %xmm5, %xmm13             # smalldens
    vmovapd %xmm6, %xmm14             # smalle
    vmovsd  const_half(%rip), %xmm15  # 0.5

    # Set up pointers
    movq    %rcx, %r8                 # r8 = flux
    addq    $40, %r8                  # r8 = flux + 40 (flux_ip1)
    # Now: RSI = ptr_s0, RDX = ptr_s, RCX = ptr_flux_i, R8 = ptr_flux_ip1, RDI = n

    testq   %rdi, %rdi
    jz      .Lrestore

.Lloop:
    # Load first 4 components of s0, s, flux_i, flux_ip1
    vmovupd (%rsi), %ymm0             # s0: rho0, vx0, vy0, vz0
    vmovupd (%rdx), %ymm1             # s:  rho,  vx,  vy,  vz
    vmovupd (%rcx), %ymm2             # flux_i:   mass, x-mom, y-mom, z-mom
    vmovupd (%r8),  %ymm3             # flux_ip1: mass, x-mom, y-mom, z-mom

    # U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0)
    vbroadcastsd %xmm0, %ymm4         # broadcast rho0
    vmulpd  %ymm0, %ymm4, %ymm4       # (rho0^2, rho0*vx0, rho0*vy0, rho0*vz0)
    vblendpd $14, %ymm4, %ymm0, %ymm4 # replace lane0 with rho0 -> U0 (mask 1110b)

    # Us = (rho, rho*vx, rho*vy, rho*vz)
    vbroadcastsd %xmm1, %ymm5         # broadcast rho
    vmulpd  %ymm1, %ymm5, %ymm5       # (rho^2, rho*vx, rho*vy, rho*vz)
    vblendpd $14, %ymm5, %ymm1, %ymm5 # replace lane0 with rho -> Us (mask 1110b)

    # flux_diff = flux_ip1 - flux_i (first 4 components)
    vsubpd  %ymm2, %ymm3, %ymm2       # ymm2 = flux_ip1 - flux_i

    # Multiply flux_diff by factor
    vbroadcastsd %xmm10, %ymm6        # broadcast factor
    vmulpd  %ymm6, %ymm2, %ymm2       # ymm2 = factor * flux_diff

    # c1*U0 + c2*Us
    vbroadcastsd %xmm11, %ymm7        # broadcast c1
    vbroadcastsd %xmm12, %ymm8        # broadcast c2
    vmulpd  %ymm4, %ymm7, %ymm7       # ymm7 = c1*U0
    vmulpd  %ymm5, %ymm8, %ymm8       # ymm8 = c2*Us
    vaddpd  %ymm8, %ymm7, %ymm7       # ymm7 = c1*U0 + c2*Us

    # W_first4 = c1*U0 + c2*Us + factor*flux_diff
    vaddpd  %ymm2, %ymm7, %ymm7       # ymm7 = W[0..3]

    # --- 5th component (energy) scalar ---
    vmovsd  32(%rsi), %xmm4           # E0
    vmovsd  32(%rdx), %xmm5           # E
    vmovsd  32(%rcx), %xmm6           # flux_i_4
    vmovsd  32(%r8),  %xmm9           # flux_ip1_4

    # U0_4 = rho0 * E0
    vmulsd  %xmm0, %xmm4, %xmm4
    # Us_4 = rho * E
    vmulsd  %xmm1, %xmm5, %xmm5
    # flux_diff_4 = flux_ip1_4 - flux_i_4
    vsubsd  %xmm6, %xmm9, %xmm9
    # factor * flux_diff_4
    vmulsd  %xmm10, %xmm9, %xmm9
    # c1*U0_4 + c2*Us_4
    vmulsd  %xmm11, %xmm4, %xmm4
    vmulsd  %xmm12, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    # W4 = c1*U0_4 + c2*Us_4 + factor*flux_diff_4
    vaddsd  %xmm9, %xmm4, %xmm4       # xmm4 = W4

    # rho' = max(W0, smalldens)
    vmovapd %xmm7, %xmm0              # copy low 128 of ymm7 (W0..W3) to xmm0
    vmaxsd  %xmm13, %xmm0, %xmm0      # rho'

    # Store rho'
    vmovsd  %xmm0, 0(%rdx)

    # Broadcast rho' for divisions
    vbroadcastsd %xmm0, %ymm9

    # Divide W_first4 by rho' -> (W0/rho', vx', vy', vz')
    vdivpd  %ymm9, %ymm7, %ymm7

    # Extract and store vx', vy', vz'
    # vx' = lane1
    vmovapd %xmm7, %xmm5
    vunpckhpd %xmm7, %xmm7, %xmm5     # xmm5 low = vx'
    vmovsd  %xmm5, 8(%rdx)

    # vy', vz' = lanes 2,3
    vextractf128 $1, %ymm7, %xmm5     # xmm5 = (vy', vz')
    vmovsd  %xmm5, 16(%rdx)           # vy'
    vunpckhpd %xmm5, %xmm5, %xmm5     # xmm5 low = vz'
    vmovsd  %xmm5, 24(%rdx)           # vz'

    # E' = max(W4/rho', smalle)
    vdivsd  %xmm0, %xmm4, %xmm4       # W4/rho'
    vmaxsd  %xmm14, %xmm4, %xmm4      # E'
    vmovsd  %xmm4, 32(%rdx)           # store E'

    # e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    # Re-extract vx', vy', vz' from ymm7
    vmovapd %xmm7, %xmm5
    vunpckhpd %xmm7, %xmm7, %xmm5     # vx'
    vmulsd  %xmm5, %xmm5, %xmm5       # vx'^2

    vextractf128 $1, %ymm7, %xmm6     # (vy', vz')
    vmovapd %xmm6, %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7       # vy'^2
    vunpckhpd %xmm6, %xmm6, %xmm6     # vz'
    vmulsd  %xmm6, %xmm6, %xmm6       # vz'^2

    vaddsd  %xmm7, %xmm5, %xmm5       # vx'^2 + vy'^2
    vaddsd  %xmm6, %xmm5, %xmm5       # + vz'^2
    vmulsd  %xmm15, %xmm5, %xmm5      # 0.5 * sum
    vsubsd  %xmm5, %xmm4, %xmm4       # E' - 0.5*sum
    vmaxsd  %xmm14, %xmm4, %xmm4      # e'
    vmovsd  %xmm4, 40(%rdx)           # store e'

    # Advance pointers
    addq    $48, %rsi                 # s0 += 6*8
    addq    $48, %rdx                 # s  += 6*8
    addq    $40, %rcx                 # flux_i   += 5*8
    addq    $40, %r8                  # flux_ip1 += 5*8

    decq    %rdi
    jnz     .Lloop

.Lrestore:
    # Restore callee-saved XMM registers
    vmovups 0(%rsp),  %xmm8
    vmovups 16(%rsp), %xmm9
    vmovups 32(%rsp), %xmm10
    vmovups 48(%rsp), %xmm11
    vmovups 64(%rsp), %xmm12
    vmovups 80(%rsp), %xmm13
    vmovups 96(%rsp), %xmm14
    vmovups 112(%rsp), %xmm15
    addq    $128, %rsp
    ret

.size spark_rkupdate, .-spark_rkupdate
