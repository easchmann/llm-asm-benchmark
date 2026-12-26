    .text
    .p2align 4
    .globl spark_rkupdate
    .type spark_rkupdate, @function
spark_rkupdate:
    # h = (c3 * dt) / dx.  The flux contribution is
    # h * (F_left - F_right).
    vmulsd      %xmm0, %xmm4, %xmm4
    vdivsd      %xmm1, %xmm4, %xmm4

    vbroadcastsd %xmm2, %ymm8       # c1
    vbroadcastsd %xmm3, %ymm9       # c2
    vbroadcastsd %xmm4, %ymm10      # h

    .p2align 4
.Lcell_loop:
    # Construct (rho0, rho0*vx0, rho0*vy0, rho0*vz0).
    vmovsd      (%rsi), %xmm7
    vbroadcastsd %xmm7, %ymm1
    vmovupd     (%rsi), %ymm0
    vmulpd      %ymm0, %ymm1, %ymm1
    vblendpd    $1, %ymm0, %ymm1, %ymm0
    vmulsd      32(%rsi), %xmm7, %xmm7   # rho0 * q0

    # Construct (rhos, rhos*vxs, rhos*vys, rhos*vzs).
    vmovsd      (%rdx), %xmm15
    vbroadcastsd %xmm15, %ymm1
    vmovupd     (%rdx), %ymm14
    vmulpd      %ymm14, %ymm1, %ymm1
    vblendpd    $1, %ymm14, %ymm1, %ymm14
    vmulsd      32(%rdx), %xmm15, %xmm15 # rhos * qs

    # First four components: c1*U0 + c2*Us + h*(F_left-F_right).
    vmovupd     (%rcx), %ymm1
    vsubpd      40(%rcx), %ymm1, %ymm1
    vmulpd      %ymm0, %ymm8, %ymm0
    vmulpd      %ymm14, %ymm9, %ymm14
    vaddpd      %ymm14, %ymm0, %ymm0
    vmulpd      %ymm1, %ymm10, %ymm1
    vaddpd      %ymm1, %ymm0, %ymm0

    # Energy component.
    vmovsd      32(%rcx), %xmm1
    vsubsd      72(%rcx), %xmm1, %xmm1
    vmulsd      %xmm2, %xmm7, %xmm7
    vmulsd      %xmm3, %xmm15, %xmm15
    vaddsd      %xmm15, %xmm7, %xmm7
    vmulsd      %xmm4, %xmm1, %xmm1
    vaddsd      %xmm1, %xmm7, %xmm7      # E_tilde

    # rho_plus = max(rho_tilde, smalldens).
    vmaxsd      %xmm5, %xmm0, %xmm15
    vbroadcastsd %xmm15, %ymm14

    # Divide all four conservative components by rho_plus.  Lanes
    # 1..3 are now the velocity components; lane 0 is replaced below.
    vdivpd      %ymm14, %ymm0, %ymm0

    # k_plus = 0.5 * (ux^2 + uy^2 + uz^2).
    vmulpd      %ymm0, %ymm0, %ymm1
    vextractf128 $1, %ymm1, %xmm11        # uy^2, uz^2
    vunpckhpd   %xmm1, %xmm1, %xmm1       # ux^2
    vaddsd      %xmm11, %xmm1, %xmm1
    vunpckhpd   %xmm11, %xmm11, %xmm11    # uz^2
    vaddsd      %xmm11, %xmm1, %xmm1
    vmulsd      .Lhalf(%rip), %xmm1, %xmm1

    # q_plus and e_plus.
    vdivsd      %xmm15, %xmm7, %xmm7
    vmaxsd      %xmm6, %xmm7, %xmm7       # q_plus
    vsubsd      %xmm1, %xmm7, %xmm11
    vmaxsd      %xmm6, %xmm11, %xmm11     # e_plus

    # Store (rho_plus, ux, uy, uz, q_plus, e_plus).
    vblendpd    $1, %ymm14, %ymm0, %ymm0
    vmovupd     %ymm0, (%rdx)
    vmovsd      %xmm7, 32(%rdx)
    vmovsd      %xmm11, 40(%rdx)

    addq        $48, %rsi
    addq        $48, %rdx
    addq        $40, %rcx
    decq        %rdi
    jne         .Lcell_loop

    vzeroupper
    ret
    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 3
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
