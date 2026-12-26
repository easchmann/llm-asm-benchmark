.section .rodata
.align 8
half: .double 0.5

.section .text
.globl spark_rkupdate
.type spark_rkupdate, @function
spark_rkupdate:
    # Arguments:
    # rdi = n (long)
    # rsi = s0 (const double*)
    # rdx = s (double*)
    # rcx = flux (const double*)
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

    # Save callee-saved XMM registers (xmm8-xmm15)
    sub $128, %rsp
    vmovdqu %xmm8,  0(%rsp)
    vmovdqu %xmm9, 16(%rsp)
    vmovdqu %xmm10, 32(%rsp)
    vmovdqu %xmm11, 48(%rsp)
    vmovdqu %xmm12, 64(%rsp)
    vmovdqu %xmm13, 80(%rsp)
    vmovdqu %xmm14, 96(%rsp)
    vmovdqu %xmm15, 112(%rsp)

    # Precompute factor = -dt/dx
    vdivsd  %xmm1, %xmm0, %xmm7          # xmm7 = dt/dx
    vxorpd  %xmm0, %xmm0, %xmm0          # xmm0 = 0
    vsubsd  %xmm7, %xmm0, %xmm7          # xmm7 = -dt/dx (factor)

    # Broadcast constants to YMM registers (constants stay in xmm8-xmm14 for scalar use)
    vbroadcastsd %xmm2, %ymm8            # ymm8 = c1 (xmm8 = c1)
    vbroadcastsd %xmm3, %ymm9            # ymm9 = c2 (xmm9 = c2)
    vbroadcastsd %xmm4, %ymm10           # ymm10 = c3 (xmm10 = c3)
    vbroadcastsd %xmm7, %ymm11           # ymm11 = factor (xmm11 = factor)
    vbroadcastsd %xmm5, %ymm12           # ymm12 = smalldens (xmm12 = smalldens)
    vbroadcastsd %xmm6, %ymm13           # ymm13 = smalle (xmm13 = smalle)
    vmovsd half(%rip), %xmm0             # load 0.5
    vbroadcastsd %xmm0, %ymm14           # ymm14 = half (xmm14 = half)

    # Set up pointers (use caller-saved registers)
    mov %rsi, %r8                        # r8 = s0_ptr
    mov %rdx, %r9                        # r9 = s_ptr
    mov %rcx, %r10                       # r10 = flux_i_ptr
    lea 40(%rcx), %r11                   # r11 = flux_ip1_ptr (5 doubles = 40 bytes)
    mov %rdi, %rax                       # rax = n (loop counter)
    test %rax, %rax
    jz .Lend

.Lloop:
    # Load s0[i]: first 4 doubles (rho0, vx0, vy0, vz0) into ymm0
    vmovupd (%r8), %ymm0
    # Load E0 (5th double) into xmm2
    vmovsd 32(%r8), %xmm2

    # Load s[i]: first 4 doubles (rho, vx, vy, vz) into ymm1
    vmovupd (%r9), %ymm1
    # Load E (5th double) into xmm3
    vmovsd 32(%r9), %xmm3

    # Load flux[i] first 4 components into ymm2
    vmovupd (%r10), %ymm2
    # Load flux[i][4] into xmm4
    vmovsd 32(%r10), %xmm4

    # Load flux[i+1] first 4 components into ymm3
    vmovupd (%r11), %ymm3
    # Load flux[i+1][4] into xmm5
    vmovsd 32(%r11), %xmm5

    # rho0 is low 64 bits of xmm0 (from ymm0)
    # rho is low 64 bits of xmm1 (from ymm1)
    # Broadcast rho0 and rho for vector multiplies
    vbroadcastsd %xmm0, %ymm4            # ymm4 = rho0
    vbroadcastsd %xmm1, %ymm5            # ymm5 = rho

    # U0_vec = [rho0, rho0*vx0, rho0*vy0, rho0*vz0]
    vmulpd %ymm4, %ymm0, %ymm6           # ymm6 = [rho0^2, rho0*vx0, rho0*vy0, rho0*vz0]
    vblendpd $0x1, %ymm4, %ymm6, %ymm6   # replace first element with rho0

    # Us_vec = [rho, rho*vx, rho*vy, rho*vz]
    vmulpd %ymm5, %ymm1, %ymm7           # ymm7 = [rho^2, rho*vx, rho*vy, rho*vz]
    vblendpd $0x1, %ymm5, %ymm7, %ymm7   # replace first element with rho

    # flux_diff_vec = flux[i+1][0..3] - flux[i][0..3]
    vsubpd %ymm2, %ymm3, %ymm15          # ymm15 = flux_diff_vec
    # term_vec = factor * flux_diff_vec
    vmulpd %ymm11, %ymm15, %ymm15        # ymm15 = factor * flux_diff_vec

    # W_vec = c1*U0_vec + c2*Us_vec + c3*term_vec
    vmulpd %ymm8, %ymm6, %ymm6           # ymm6 = c1 * U0_vec
    vmulpd %ymm9, %ymm7, %ymm7           # ymm7 = c2 * Us_vec
    vmulpd %ymm10, %ymm15, %ymm15        # ymm15 = c3 * term_vec
    vaddpd %ymm7, %ymm6, %ymm6           # ymm6 = c1*U0 + c2*Us
    vaddpd %ymm15, %ymm6, %ymm6          # ymm6 = W_vec (first 4 components)

    # ----- Scalar 5th component (k=4) -----
    # U0_4 = rho0 * E0
    vmulsd %xmm2, %xmm0, %xmm6           # xmm6 = rho0 * E0
    # Us_4 = rho * E
    vmulsd %xmm3, %xmm1, %xmm7           # xmm7 = rho * E
    # flux_diff_4 = flux[i+1][4] - flux[i][4]
    vsubsd %xmm4, %xmm5, %xmm4           # xmm4 = flux_diff_4
    # term_4 = factor * flux_diff_4
    vmulsd %xmm11, %xmm4, %xmm4          # xmm4 = factor * flux_diff_4
    # W_4 = c1*U0_4 + c2*Us_4 + c3*term_4
    vmulsd %xmm8, %xmm6, %xmm6           # c1 * U0_4
    vmulsd %xmm9, %xmm7, %xmm7           # c2 * Us_4
    vmulsd %xmm10, %xmm4, %xmm4          # c3 * term_4
    vaddsd %xmm7, %xmm6, %xmm6
    vaddsd %xmm4, %xmm6, %xmm6           # xmm6 = W_4

    # Extract W0..W3 from ymm6 (W_vec)
    vextractf128 $0, %ymm6, %xmm7        # xmm7 = [W0, W1]
    vextractf128 $1, %ymm6, %xmm15       # xmm15 = [W2, W3]
    # Get W1 into low of xmm1
    vpermilpd $0x1, %xmm7, %xmm1         # xmm1 = [W1, W0]
    # Get W3 into low of xmm3
    vpermilpd $0x1, %xmm15, %xmm3        # xmm3 = [W3, W2]
    # Now:
    # xmm7 low = W0
    # xmm1 low = W1
    # xmm15 low = W2
    # xmm3 low = W3

    # rho' = max(W0, smalldens)
    vmaxsd %xmm12, %xmm7, %xmm0          # xmm0 = rho' (xmm12 = smalldens)

    # vx', vy', vz' = W1/rho', W2/rho', W3/rho'
    vdivsd %xmm0, %xmm1, %xmm1           # xmm1 = vx'
    vdivsd %xmm0, %xmm15, %xmm2          # xmm2 = vy'
    vdivsd %xmm0, %xmm3, %xmm3           # xmm3 = vz'

    # E' = max(W_4 / rho', smalle)
    vdivsd %xmm0, %xmm6, %xmm6           # xmm6 = W_4 / rho'
    vmaxsd %xmm13, %xmm6, %xmm6          # xmm6 = E' (xmm13 = smalle)

    # e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
    vmulsd %xmm1, %xmm1, %xmm1           # vx'^2
    vmulsd %xmm2, %xmm2, %xmm2           # vy'^2
    vmulsd %xmm3, %xmm3, %xmm3           # vz'^2
    vaddsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm3, %xmm1, %xmm1           # xmm1 = sum of squares
    vmulsd %xmm14, %xmm1, %xmm1          # 0.5 * sum
    vmovapd %xmm6, %xmm7                 # copy E' to xmm7
    vsubsd %xmm1, %xmm7, %xmm7           # xmm7 = E' - 0.5*sum
    vmaxsd %xmm13, %xmm7, %xmm7          # xmm7 = e'

    # Store results to s[i]
    vmovsd %xmm0, (%r9)                  # rho'
    vmovsd %xmm1, 8(%r9)                 # vx'
    vmovsd %xmm2, 16(%r9)                # vy'
    vmovsd %xmm3, 24(%r9)                # vz'
    vmovsd %xmm6, 32(%r9)                # E'
    vmovsd %xmm7, 40(%r9)                # e'

    # Advance pointers
    add $48, %r8                         # s0_ptr += 6*8
    add $48, %r9                         # s_ptr += 6*8
    add $40, %r10                        # flux_i_ptr += 5*8
    add $40, %r11                        # flux_ip1_ptr += 5*8

    dec %rax
    jnz .Lloop

.Lend:
    # Restore callee-saved XMM registers
    vmovdqu 0(%rsp), %xmm8
    vmovdqu 16(%rsp), %xmm9
    vmovdqu 32(%rsp), %xmm10
    vmovdqu 48(%rsp), %xmm11
    vmovdqu 64(%rsp), %xmm12
    vmovdqu 80(%rsp), %xmm13
    vmovdqu 96(%rsp), %xmm14
    vmovdqu 112(%rsp), %xmm15
    add $128, %rsp

    vzeroupper
    ret

.size spark_rkupdate, .-spark_rkupdate
