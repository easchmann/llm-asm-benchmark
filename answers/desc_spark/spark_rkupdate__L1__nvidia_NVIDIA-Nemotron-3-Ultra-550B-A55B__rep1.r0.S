.section .rodata
.align 16
sign_mask:
    .quad 0x8000000000000000, 0      # sign bit for negation
half:
    .quad 0x3fe0000000000000, 0      # 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

    mov     r9, rdi                 # r9 = loop counter (n)
    test    r9, r9
    jz      .Lend                   # n >= 1 per spec, but be safe

    lea     r8, [rcx + 40]          # r8 = flux_ip1_ptr (flux + 40)

    # factor = -dt/dx
    vdivsd  xmm7, xmm0, xmm1        # xmm7 = dt/dx
    vxorpd  xmm7, xmm7, [rel sign_mask]  # xmm7 = -dt/dx

    # Broadcast constants to YMM for vector arithmetic
    vbroadcastsd ymm2, xmm2         # ymm2 = c1
    vbroadcastsd ymm3, xmm3         # ymm3 = c2
    vbroadcastsd ymm4, xmm4         # ymm4 = c3
    vbroadcastsd ymm7, xmm7         # ymm7 = factor

.Lloop:
    # Load rho0, rho (component 0)
    vmovsd  xmm0, [rsi]             # rho0
    vmovsd  xmm1, [rdx]             # rho

    # Load components 1-4 (vx,vy,vz,E) for s0 and s
    vmovupd ymm0, [rsi + 8]         # [vx0, vy0, vz0, E0]
    vmovupd ymm1, [rdx + 8]         # [vx, vy, vz, E]

    # Load flux face i and i+1: mass (component 0) and components 1-4
    vmovsd  xmm8, [rcx]             # flux_i_mass
    vmovsd  xmm9, [r8]              # flux_ip1_mass
    vmovupd ymm8, [rcx + 8]         # flux_i_1to4
    vmovupd ymm9, [r8 + 8]          # flux_ip1_1to4

    # U0_1to4 = rho0 * [vx0,vy0,vz0,E0]
    vbroadcastsd ymm10, xmm0
    vmulpd  ymm10, ymm10, ymm0      # ymm10 = U0_1to4

    # Us_1to4 = rho * [vx,vy,vz,E]
    vbroadcastsd ymm11, xmm1
    vmulpd  ymm11, ymm11, ymm1      # ymm11 = Us_1to4

    # flux_diff_1to4 = flux_ip1_1to4 - flux_i_1to4
    vsubpd  ymm12, ymm9, ymm8
    # scale by factor
    vmulpd  ymm12, ymm12, ymm7      # ymm12 = flux_diff_scaled

    # W_1to4 = c1*U0_1to4 + c2*Us_1to4 + c3*flux_diff_scaled
    vmulpd  ymm13, ymm2, ymm10      # ymm13 = c1*U0
    vfmadd231pd ymm13, ymm3, ymm11  # ymm13 += c2*Us
    vfmadd231pd ymm13, ymm4, ymm12  # ymm13 += c3*flux_diff

    # W0 = c1*rho0 + c2*rho + c3*(flux_ip1_mass - flux_i_mass)
    vsubsd  xmm10, xmm9, xmm8       # xmm10 = flux_diff_mass
    vmulsd  xmm11, xmm2, xmm0       # xmm11 = c1*rho0
    vfmadd231sd xmm11, xmm3, xmm1   # xmm11 += c2*rho
    vfmadd231sd xmm11, xmm4, xmm10  # xmm11 = W0

    # rho' = max(W0, smalldens)
    vmaxsd  xmm12, xmm11, xmm5      # xmm12 = rho'

    # Compute velocities and E_tmp = W_1to4 / rho'
    vbroadcastsd ymm14, xmm12
    vdivpd  ymm14, ymm13, ymm14     # ymm14 = [vx', vy', vz', E'_tmp]

    # Extract vz' for storage (lane 2 = low 64 of high 128)
    vextractf128 xmm13, ymm14, 1    # xmm13 = [vz', E'_tmp]
    vmovsd  [rdx + 24], xmm13       # store vz'

    # Extract E'_tmp (now in high 64 of xmm13) and compute E' = max(E'_tmp, smalle)
    vpermilpd xmm13, xmm13, 1       # swap -> [E'_tmp, vz']
    vmaxsd  xmm15, xmm13, xmm6      # xmm15 = E'

    # Compute sum of squares of vx', vy', vz'
    vmulpd  ymm13, ymm14, ymm14     # ymm13 = squares
    vextractf128 xmm0, ymm13, 0     # xmm0 = [vx'^2, vy'^2]
    vextractf128 xmm1, ymm13, 1     # xmm1 = [vz'^2, E'_tmp^2]
    vhaddpd xmm0, xmm0, xmm0        # xmm0 = [vx'^2+vy'^2, vx'^2+vy'^2]
    vaddsd  xmm0, xmm0, xmm1        # xmm0 low = vx'^2+vy'^2+vz'^2
    vmovsd  xmm1, [rel half]        # 0.5
    vmulsd  xmm0, xmm0, xmm1        # xmm0 = 0.5 * sum_sq

    # e' = max(E' - 0.5*sum_sq, smalle)
    vsubsd  xmm1, xmm15, xmm0
    vmaxsd  xmm1, xmm1, xmm6        # xmm1 = e'

    # Store results: rho', vx', vy', vz', E', e'
    vmovsd  [rdx], xmm12            # rho'
    vextractf128 xmm0, ymm14, 0     # xmm0 = [vx', vy']
    vmovupd [rdx + 8], xmm0         # vx', vy'
    # vz' already stored at +24
    vmovsd  [rdx + 32], xmm15       # E'
    vmovsd  [rdx + 40], xmm1        # e'

    # Advance pointers
    add     rsi, 48                 # s0 += 48
    add     rdx, 48                 # s  += 48
    add     rcx, 40                 # flux_i += 40
    add     r8, 40                  # flux_ip1 += 40

    dec     r9
    jnz     .Lloop

.Lend:
    ret

.size spark_rkupdate, .-spark_rkupdate
