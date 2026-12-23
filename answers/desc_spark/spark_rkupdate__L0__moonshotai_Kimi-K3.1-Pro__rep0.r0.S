    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Arguments:
    #   rdi = n, rsi = s0, rdx = s, rcx = flux
    #   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2
    #   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

    # Keep -r, where r = dt / dx.  Multiplication by -r is exactly the
    # required negation of r * (fr[v] - fl[v]) for ordinary IEEE values.
    vdivsd      %xmm1, %xmm0, %xmm0
    vxorpd      .Lsign_mask(%rip), %xmm0, %xmm0

    # Vector constants for components VELX through ENER.
    vbroadcastsd %xmm0, %ymm10             # -r
    vbroadcastsd %xmm2, %ymm7              # c1
    vbroadcastsd %xmm3, %ymm8              # c2
    vbroadcastsd %xmm4, %ymm9              # c3

    xorl        %eax, %eax

.Lcell_loop:
    # Load the two old densities.
    vmovsd      0(%rsi), %xmm11            # s0 density
    vmovsd      0(%rdx), %xmm12            # s density

    # u[0], scalar.
    vmulsd      %xmm11, %xmm2, %xmm1       # c1 * u0[0]
    vmulsd      %xmm12, %xmm3, %xmm14      # c2 * us[0]
    vaddsd      %xmm14, %xmm1, %xmm1

    vmovsd      40(%rcx), %xmm14           # fr[0]
    vsubsd      0(%rcx), %xmm14, %xmm14    # fr[0] - fl[0]
    vmulsd      %xmm0, %xmm14, %xmm14      # -(r * difference)
    vmulsd      %xmm4, %xmm14, %xmm14      # c3 * ...
    vaddsd      %xmm14, %xmm1, %xmm1

    # rho = u[0] > smalldens ? u[0] : smalldens.
    vmaxsd      %xmm5, %xmm1, %xmm1

    # Form u[1..4].  The four values in each vector are, in order,
    # x-momentum, y-momentum, z-momentum, and total energy.
    vbroadcastsd %xmm11, %ymm11
    vbroadcastsd %xmm12, %ymm12

    vmulpd      8(%rsi), %ymm11, %ymm14    # u0[1..4]
    vmulpd      %ymm7, %ymm14, %ymm14      # c1 * u0[1..4]

    vmulpd      8(%rdx), %ymm12, %ymm13    # us[1..4]
    vmulpd      %ymm8, %ymm13, %ymm13      # c2 * us[1..4]
    vaddpd      %ymm13, %ymm14, %ymm13

    vmovupd     48(%rcx), %ymm14           # fr[1..4]
    vsubpd      8(%rcx), %ymm14, %ymm14    # fr[1..4] - fl[1..4]
    vmulpd      %ymm10, %ymm14, %ymm14
    vmulpd      %ymm9, %ymm14, %ymm14
    vaddpd      %ymm14, %ymm13, %ymm13     # u[1..4]

    # Divide momenta and energy by rho.
    vbroadcastsd %xmm1, %ymm11
    vdivpd      %ymm11, %ymm13, %ymm13     # vx, vy, vz, unclamped e

    vmovsd      %xmm1, 0(%rdx)             # density

    # The upper 128 bits contain vz and e.  Extract and clamp e.
    vextractf128 $1, %ymm13, %xmm14
    vpermilpd   $1, %xmm14, %xmm15         # low double = unclamped e

    # With smalle as the first source, this also implements the C
    # conditional's behavior for an unordered e.
    vmaxsd      %xmm15, %xmm6, %xmm15

    vmovups     %xmm13, 8(%rdx)            # vx, vy
    vmovsd      %xmm14, 24(%rdx)           # vz
    vmovsd      %xmm15, 32(%rdx)           # clamped e

    # ei = e - 0.5 * (vx*vx + vy*vy + vz*vz).
    vmulpd      %xmm13, %xmm13, %xmm12     # vx*vx, vy*vy
    vmulsd      %xmm14, %xmm14, %xmm11     # vz*vz
    vunpckhpd   %xmm12, %xmm12, %xmm1      # vy*vy
    vaddsd      %xmm1, %xmm12, %xmm12
    vaddsd      %xmm11, %xmm12, %xmm12
    vmulsd      .Lhalf(%rip), %xmm12, %xmm12
    vsubsd      %xmm12, %xmm15, %xmm14

    # b[EINT] = smalle > ei ? smalle : ei.
    vmaxsd      %xmm14, %xmm6, %xmm14
    vmovsd      %xmm14, 40(%rdx)

    addq        $48, %rsi
    addq        $48, %rdx
    addq        $40, %rcx
    incq        %rax
    cmpq        %rdi, %rax
    jne         .Lcell_loop

    vzeroupper
    ret

    .size spark_rkupdate, .-spark_rkupdate

    .section .rodata
    .p2align 4
.Lsign_mask:
    .quad 0x8000000000000000
    .quad 0
.Lhalf:
    .double 0.5

    .section .note.GNU-stack,"",@progbits
