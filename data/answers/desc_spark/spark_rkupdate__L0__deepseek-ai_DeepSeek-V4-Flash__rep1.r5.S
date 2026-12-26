    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Arguments:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle

    # Use stack for temporaries. Allocate 256 bytes.
    subq    $256, %rsp

    # Save constants to stack slots for fast access
    vmovsd  %xmm0, 0(%rsp)      # dt
    vmovsd  %xmm1, 8(%rsp)      # dx
    vmovsd  %xmm2, 16(%rsp)     # c1
    vmovsd  %xmm3, 24(%rsp)     # c2
    vmovsd  %xmm4, 32(%rsp)     # c3
    vmovsd  %xmm5, 40(%rsp)     # smalldens
    vmovsd  %xmm6, 48(%rsp)     # smalle

    # r = dt / dx
    vdivsd  8(%rsp), %xmm0, %xmm0
    vmovsd  %xmm0, 56(%rsp)     # r

    # Prepare loop counters
    xorl    %eax, %eax          # i = 0

.Lloop:
    cmpq    %rdi, %rax
    jge     .Lend

    # Compute offsets: 48*i for state, 40*i for flux
    movq    %rax, %r8
    imulq   $6, %r8
    shlq    $3, %r8             # 48*i
    movq    %rax, %r9
    imulq   $5, %r9
    shlq    $3, %r9             # 40*i

    leaq    (%rsi,%r8), %r10    # a = s0 + 6*i
    leaq    (%rdx,%r8), %r11    # b = s + 6*i
    leaq    (%rcx,%r9), %r12    # fl = flux + 5*i
    leaq    40(%r12), %r13      # fr = fl + 5 doubles

    # Compute u0[0..4] from a
    vmovsd  0(%r10), %xmm7      # dens
    vmovsd  8(%r10), %xmm8      # vx
    vmulsd  %xmm7, %xmm8, %xmm9  # dens*vx
    vmovsd  16(%r10), %xmm8     # vy
    vmulsd  %xmm7, %xmm8, %xmm10 # dens*vy
    vmovsd  24(%r10), %xmm8     # vz
    vmulsd  %xmm7, %xmm8, %xmm11 # dens*vz
    vmovsd  32(%r10), %xmm8     # energ
    vmulsd  %xmm7, %xmm8, %xmm12 # dens*energy

    # Store u0 in stack 64..104
    vmovsd  %xmm7,  64(%rsp)
    vmovsd  %xmm9,  72(%rsp)
    vmovsd  %xmm10, 80(%rsp)
    vmovsd  %xmm11, 88(%rsp)
    vmovsd  %xmm12, 96(%rsp)

    # Compute us[0..4] from b
    vmovsd  0(%r11), %xmm7      # dens
    vmovsd  8(%r11), %xmm8      # vx
    vmulsd  %xmm7, %xmm8, %xmm9
    vmovsd  16(%r11), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm10
    vmovsd  24(%r11), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm11
    vmovsd  32(%r11), %xmm8
    vmulsd  %xmm7, %xmm8, %xmm12

    # Store us in stack 104..144
    vmovsd  %xmm7,  104(%rsp)
    vmovsd  %xmm9,  112(%rsp)
    vmovsd  %xmm10, 120(%rsp)
    vmovsd  %xmm11, 128(%rsp)
    vmovsd  %xmm12, 136(%rsp)

    # Load r
    vmovsd  56(%rsp), %xmm0     # r

    # Loop over v=0..4
    xorl    %ebx, %ebx
.Lvloop:
    cmpl    $5, %ebx
    jge     .Lvloop_end

    # compute -r*(fr[v]-fl[v])
    vmovsd  (%r13,%rbx,8), %xmm1 # fr[v]
    vmovsd  (%r12,%rbx,8), %xmm2 # fl[v]
    vsubsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1  # r * (diff)
    vxorpd  %xmm15, %xmm15, %xmm15
    vsubsd  %xmm1, %xmm15, %xmm1 # negate

    # c3 * that
    vmulsd  32(%rsp), %xmm1, %xmm1

    # c1*u0[v] + c2*us[v]
    vmovsd  64(%rsp,%rbx,8), %xmm2
    vmovsd  104(%rsp,%rbx,8), %xmm3
    vmulsd  16(%rsp), %xmm2, %xmm2
    vmulsd  24(%rsp), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2  # u[v]

    # store u[v] back into 64..104
    vmovsd  %xmm2, 64(%rsp,%rbx,8)

    incl    %ebx
    jmp     .Lvloop
.Lvloop_end:

    # rho = max(u0[0], smalldens)
    vmovsd  64(%rsp), %xmm0
    vmovsd  40(%rsp), %xmm1
    vucomisd %xmm1, %xmm0
    ja      .Ldens_ok
    vmovapd %xmm1, %xmm0
.Ldens_ok:
    vmovsd  %xmm0, 0(%r11)       # b[DENS]

    # vx = u[1]/rho
    vmovsd  72(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 8(%r11)

    # vy = u[2]/rho
    vmovsd  80(%rsp), %xmm2
    vdivsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, 16(%r11)

    # vz = u[3]/rho
    vmovsd  88(%rsp), %xmm3
    vdivsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, 24(%r11)

    # e = max(u[4]/rho, smalle)
    vmovsd  96(%rsp), %xmm4
    vdivsd  %xmm0, %xmm4, %xmm4
    vmovsd  48(%rsp), %xmm5
    vucomisd %xmm5, %xmm4
    ja      .Le_ok
    vmovapd %xmm5, %xmm4
.Le_ok:
    vmovsd  %xmm4, 32(%r11)      # b[ENER]

    # ei = e - 0.5*(vx^2+vy^2+vz^2)
    vmovsd  8(%r11), %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vmovsd  16(%r11), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  24(%r11), %xmm7
    vmulsd  %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulsd  .Lhalf(%rip), %xmm6, %xmm6
    vsubsd  %xmm6, %xmm4, %xmm6

    # ei = max(ei, smalle)
    vmovsd  48(%rsp), %xmm7
    vucomisd %xmm7, %xmm6
    ja      .Lei_ok
    vmovapd %xmm7, %xmm6
.Lei_ok:
    vmovsd  %xmm6, 40(%r11)      # b[EINT]

    incq    %rax
    jmp     .Lloop

.Lend:
    addq    $256, %rsp
    ret

.section .rodata
.Lhalf: .double 0.5
.size spark_rkupdate, .-spark_rkupdate
