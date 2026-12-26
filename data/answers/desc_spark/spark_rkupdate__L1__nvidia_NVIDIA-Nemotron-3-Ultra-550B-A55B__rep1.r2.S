.section .rodata
.align 16
sign_mask:
    .quad 0x8000000000000000, 0x8000000000000000  # sign bit for negation (2x64 for YMM)
half:
    .quad 0x3fe0000000000000, 0x3fe0000000000000  # 0.5 (2x64 for YMM)

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

    movq    %rdi, %r12            # r12 = n (loop counter)
    movq    %rsi, %r13            # r13 = s0
    movq    %rdx, %r14            # r14 = s
    movq    %rcx, %r15            # r15 = flux (face i)
    leaq    40(%rcx), %rbx        # rbx = flux + 40 (face i+1)

    # factor = -dt/dx
    vdivsd  %xmm1, %xmm0, %xmm7   # xmm7 = dt/dx  (corrected order: xmm0/xmm1)
    vxorpd  sign_mask(%rip), %xmm7, %xmm7  # xmm7 = -dt/dx

    # Broadcast constants to YMM for vector arithmetic
    vbroadcastsd %xmm2, %ymm2     # ymm2 = c1
    vbroadcastsd %xmm3, %ymm3     # ymm3 = c2
    vbroadcastsd %xmm4, %ymm4     # ymm4 = c3
    vbroadcastsd %xmm7, %ymm7     # ymm7 = factor
    vbroadcastsd %xmm5, %ymm5     # ymm5 = smalldens (for maxpd later if needed)
    vbroadcastsd %xmm6, %ymm6     # ymm6 = smalle (for maxpd later if needed)

    testq   %r12, %r12
    jz      .Lend

.Lloop:
    # Load rho0, rho (component 0)
    vmovsd  (%r13), %xmm0         # rho0
    vmovsd  (%r14), %xmm1         # rho

    # Load components 1-4 (vx,vy,vz,E) for s0 and s
    vmovupd 8(%r13), %ymm0        # [vx0, vy0, vz0, E0]
    vmovupd 8(%r14), %ymm1        # [vx, vy, vz, E]

    # Load flux face i and i+1: mass (component 0) and components 1-4
    vmovsd  (%r15), %xmm8         # flux_i_mass
    vmovsd  (%rbx), %xmm9         # flux_ip1_mass
    vmovupd 8(%r15), %ymm8        # flux_i_1to4
    vmovupd 8(%rbx), %ymm9        # flux_ip1_1to4

    # U0_1to4 = rho0 * [vx0,vy0,vz0,E0]
    vbroadcastsd %xmm0, %ymm10
    vmulpd  %ymm0, %ymm10, %ymm10     # ymm10 = U0_1to4

    # Us_1to4 = rho * [vx,vy,vz,E]
    vbroadcastsd %xmm1, %ymm11
    vmulpd  %ymm1, %ymm11, %ymm11     # ymm11 = Us_1to4

    # flux_diff_1to4 = flux_ip1_1to4 - flux_i_1to4
    vsubpd  %ymm8, %ymm9, %ymm12
    # scale by factor
    vmulpd  %ymm7, %ymm12, %ymm12     # ymm12 = flux_diff_scaled

    # W_1to4 = c1*U0_1to4 + c2*Us_1to4 + c3*flux_diff_scaled
    vmulpd  %ymm2, %ymm10, %ymm13     # ymm13 = c1*U0
    vfmadd231pd %ymm3, %ymm11, %ymm13 # ymm13 += c2*Us
    vfmadd231pd %ymm4, %ymm12, %ymm13 # ymm13 += c3*flux_diff

    # W0 = c1*rho0 + c2*rho + c3*(flux_ip1_mass - flux_i_mass)
    vsubsd  %xmm8, %xmm9, %xmm10      # xmm10 = flux_diff_mass
    vmulsd  %xmm2, %xmm0, %xmm11      # xmm11 = c1*rho0
    vfmadd231sd %xmm3, %xmm1, %xmm11  # xmm11 += c2*rho
    vfmadd231sd %xmm4, %xmm10, %xmm11 # xmm11 = W0

    # rho' = max(W0, smalldens)
    vmaxsd  %xmm5, %xmm11, %xmm12     # xmm12 = rho'

    # Compute velocities and E_tmp = W_1to4 / rho'
    vbroadcastsd %xmm12, %ymm14
    vdivpd  %ymm14, %ymm13, %ymm14    # ymm14 = [vx', vy', vz', E'_tmp]

    # Extract vz' (lane 2) and E'_tmp (lane 3) from high 128 bits
    vextractf128 $1, %ymm14, %xmm13   # xmm13 = [vz', E'_tmp]

    # Store vz' at offset 24
    vmovsd  %xmm13, 24(%r14)

    # Extract E'_tmp (high 64 of xmm13) and compute E' = max(E'_tmp, smalle)
    vpermilpd $1, %xmm13, %xmm13      # swap -> [E'_tmp, vz']
    vmaxsd  %xmm6, %xmm13, %xmm15     # xmm15 = E'

    # Compute sum of squares of vx', vy', vz'
    vmulpd  %ymm14, %ymm14, %ymm13    # ymm13 = squares
    vextractf128 $0, %ymm13, %xmm0    # xmm0 = [vx'^2, vy'^2]
    vextractf128 $1, %ymm13, %xmm1    # xmm1 = [vz'^2, E'_tmp^2]
    vhaddpd %xmm0, %xmm0, %xmm0       # xmm0 = [vx'^2+vy'^2, vx'^2+vy'^2]
    vaddsd  %xmm1, %xmm0, %xmm0       # xmm0 low = vx'^2+vy'^2+vz'^2
    vmulsd  half(%rip), %xmm0, %xmm0  # xmm0 = 0.5 * sum_sq

    # e' = max(E' - 0.5*sum_sq, smalle)
    vsubsd  %xmm0, %xmm15, %xmm1
    vmaxsd  %xmm6, %xmm1, %xmm1       # xmm1 = e'

    # Store results: rho', vx', vy', vz', E', e'
    vmovsd  %xmm12, (%r14)            # rho'
    vextractf128 $0, %ymm14, %xmm0    # xmm0 = [vx', vy']
    vmovupd %xmm0, 8(%r14)            # vx', vy'
    # vz' already stored at +24
    vmovsd  %xmm15, 32(%r14)          # E'
    vmovsd  %xmm1, 40(%r14)           # e'

    # Advance pointers
    addq    $48, %r13                 # s0 += 48
    addq    $48, %r14                 # s  += 48
    addq    $40, %r15                 # flux_i += 40
    addq    $40, %rbx                 # flux_ip1 += 40

    decq    %r12
    jnz     .Lloop

.Lend:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spark_rkupdate, .-spark_rkupdate
