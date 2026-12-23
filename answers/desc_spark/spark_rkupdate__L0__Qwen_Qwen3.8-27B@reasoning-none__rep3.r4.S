    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# ABI: rdi=n, rsi=s0, rdx=s, rcx=flux
#      xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

spark_rkupdate:
    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    push    %r10
    push    %r11

    # Compute r = dt / dx
    divsd   %xmm1, %xmm0
    # Save constants
    movsd   %xmm0, %xmm8            # xmm8 = r
    movsd   %xmm2, %xmm9            # xmm9 = c1
    movsd   %xmm3, %xmm10           # xmm10 = c2
    movsd   %xmm4, %xmm11           # xmm11 = c3
    movsd   %xmm5, %xmm12           # xmm12 = smalldens
    movsd   %xmm6, %xmm13           # xmm13 = smalle

    # Set up loop counter
    movq    %rdi, %r15
    xorl    %r12d, %r12d
    cmpq    %r15, %r12
    je      .Lend

.Lloop:
    # rbx = s0 + 6*i (byte offset: 6*8*i = 48*i)
    # Use index register with scale 8, then multiply by 6
    movq    %r12, %r13
    shlq    $3, %r13
    leaq    (%rsi,%r13,6), %rbx     # s0 + i*48

    # r10 = s + 48*i
    leaq    (%rdx,%r13,6), %r10     # s + i*48

    # r11 = flux + 5*i
    movq    %r12, %r14
    shlq    $3, %r14
    leaq    (%rcx,%r14,5), %r11     # flux + i*40

    # r15 was n, but we need r14 for flux right face
    # Actually r14 was used. Let me restructure.

.Lloop2:
    # We need to be more careful with register allocation
    # Let me restart the loop with better planning

    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    push    %rbp
    push    %r15
    push    %r14
    push    %r13
    push    %r12
    push    %rbx
    push    %r10
    push    %r11

    # Compute r = dt / dx
    divsd   %xmm1, %xmm0
    # Save constants in xmm8-xmm13
    movsd   %xmm0, %xmm8            # xmm8 = r
    movsd   %xmm2, %xmm9            # xmm9 = c1
    movsd   %xmm3, %xmm10           # xmm10 = c2
    movsd   %xmm4, %xmm11           # xmm11 = c3
    movsd   %xmm5, %xmm12           # xmm12 = smalldens
    movsd   %xmm6, %xmm13           # xmm13 = smalle

    # Set up loop counter
    movq    %rdi, %r15              # r15 = n
    xorl    %r12d, %r12d            # r12 = i
    cmpq    %r15, %r12
    je      .Lend

.Lloop:
    # Compute offsets
    # s0_offset = i * 48
    # s_offset = i * 48
    # fl_offset = i * 40
    # fr_offset = (i+1) * 40

    movq    %r12, %rbx
    shlq    $3, %rbx                # rbx = i * 8
    leaq    (%rsi,%rbx,6), %r10     # r10 = s0 + i*48
    leaq    (%rdx,%rbx,6), %r11     # r11 = s + i*48
    leaq    (%rcx,%rbx,5), %r13     # r13 = flux + i*40
    addq    $40, %r13
    leaq    (%rcx,%rbx,5), %r14
    leaq    40(%r14), %r14          # r14 = flux + (i+1)*40

    # Load u0 values from s0 (r10)
    # u0[0] = s0[i*48]
    movsd   0(%r10),  %xmm16        # u0[0]
    # u0[1] = s0[i*48] * s0[i*48+8]
    movsd   0(%r10),  %xmm17
    mulsd   8(%r10),  %xmm17        # u0[1]
    # u0[2] = s0[i*48] * s0[i*48+16]
    movsd   0(%r10),  %xmm15
    mulsd   16(%r10), %xmm15        # u0[2]
    # u0[3] = s0[i*48] * s0[i*48+24]
    movsd   0(%r10),  %xmm14
    mulsd   24(%r10), %xmm14        # u0[3]
    # u0[4] = s0[i*48] * s0[i*48+32]
    movsd   0(%r10),  %xmm7
    mulsd   32(%r10), %xmm7         # u0[4]

    # Load us values from s (r11)
    # us[0] = s[i*48]
    movsd   0(%r11),  %xmm1
    # us[1] = s[i*48] * s[i*48+8]
    movsd   0(%r11),  %xmm0
    mulsd   8(%r11),  %xmm0         # us[1]
    # us[2] = s[i*48] * s[i*48+16]
    movsd   0(%r11),  %xmm2
    mulsd   16(%r11), %xmm2         # us[2]
    # us[3] = s[i*48] * s[i*48+24]
    movsd   0(%r11),  %xmm3
    mulsd   24(%r11), %xmm3         # us[3]
    # us[4] = s[i*48] * s[i*48+32]
    movsd   0(%r11),  %xmm4
    mulsd   32(%r11), %xmm4         # us[4]

    # Compute u[v] = c1*u0[v] + c2*us[v] + c3*(-r*(fr[v]-fl[v]))
    # v=0
    mulsd   %xmm9, %xmm16           # c1*u0[0]
    mulsd   %xmm10, %xmm1           # c2*us[0]
    addsd   %xmm1, %xmm16           # sum
    # flux diff for v=0
    movsd   0(%r13),  %xmm5         # fl[0]
    movsd   0(%r14),  %xmm6         # fr[0]
    subsd   %xmm5, %xmm6            # fr[0] - fl[0]
    mulsd   %xmm8, %xmm6            # r*(diff)
    mulsd   %xmm11, %xmm6           # c3*r*(diff)
    andpd   .Lmask(%rip), %xmm6     # negate
    addsd   %xmm6, %xmm16           # u[0]

    # v=1
    mulsd   %xmm9, %xmm17           # c1*u0[1]
    mulsd   %xmm10, %xmm0           # c2*us[1]
    addsd   %xmm0, %xmm17           # sum
    movsd   8(%r13),  %xmm5         # fl[1]
    movsd   8(%r14),  %xmm6         # fr[1]
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    andpd   .Lmask(%rip), %xmm6
    addsd   %xmm6, %xmm17           # u[1]

    # v=2
    mulsd   %xmm9, %xmm15           # c1*u0[2]
    mulsd   %xmm10, %xmm2           # c2*us[2]
    addsd   %xmm2, %xmm15           # sum
    movsd   16(%r13), %xmm5         # fl[2]
    movsd   16(%r14), %xmm6         # fr[2]
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    andpd   .Lmask(%rip), %xmm6
    addsd   %xmm6, %xmm15           # u[2]

    # v=3
    mulsd   %xmm9, %xmm14           # c1*u0[3]
    mulsd   %xmm10, %xmm3           # c2*us[3]
    addsd   %xmm3, %xmm14           # sum
    movsd   24(%r13), %xmm5         # fl[3]
    movsd   24(%r14), %xmm6         # fr[3]
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    andpd   .Lmask(%rip), %xmm6
    addsd   %xmm6, %xmm14           # u[3]

    # v=4
    mulsd   %xmm9, %xmm7            # c1*u0[4]
    mulsd   %xmm10, %xmm4           # c2*us[4]
    addsd   %xmm4, %xmm7            # sum
    movsd   32(%r13), %xmm5         # fl[4]
    movsd   32(%r14), %xmm6         # fr[4]
    subsd   %xmm5, %xmm6
    mulsd   %xmm8, %xmm6
    mulsd   %xmm11, %xmm6
    andpd   .Lmask(%rip), %xmm6
    addsd   %xmm6, %xmm7            # u[4]

    # rho = max(u[0], smalldens)
    maxsd   %xmm12, %xmm16          # xmm16 = rho

    # Compute velocities
    # vx = u[1] / rho
    movsd   %xmm17, %xmm5
    divsd   %xmm16, %xmm5           # vx
    # vy = u[2] / rho
    movsd   %xmm15, %xmm6
    divsd   %xmm16, %xmm6           # vy
    # vz = u[3] / rho
    divsd   %xmm16, %xmm3           # xmm3 = vz

    # e = u[4] / rho
    divsd   %xmm16, %xmm7           # e
    # e = max(smalle, e)
    maxsd   %xmm13, %xmm7

    # Compute kinetic energy = 0.5*(vx^2 + vy^2 + vz^2)
    mulsd   %xmm5, %xmm0            # vx^2
    mulsd   %xmm6, %xmm2            # vy^2
    mulsd   %xmm3, %xmm1            # vz^2
    addsd   %xmm2, %xmm0            # vx^2 + vy^2
    addsd   %xmm1, %xmm0            # + vz^2
    mulsd   .Lhalf(%rip), %xmm0     # * 0.5

    # ei = e - kinetic_energy
    subsd   %xmm0, %xmm7
    # eint = max(smalle, ei)
    maxsd   %xmm13, %xmm7

    # Store results to s (r11)
    movsd   %xmm16, 0(%r11)         # DENS
    movsd   %xmm5,  8(%r11)         # VELX
    movsd   %xmm6,  16(%r11)        # VELY
    movsd   %xmm3,  24(%r11)        # VELZ
    movsd   %xmm7,  32(%r11)        # ENER
    movsd   %xmm7,  40(%r11)        # EINT

    incq    %r12
    cmpq    %r15, %r12
    jl      .Lloop

.Lend:
    popq    %r11
    popq    %r10
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.Lhalf:
    .quad   0x3FE0000000000000    # 0.5
.Lmask:
    .quad   0x8000000000000000    # sign bit for double (negate)
    .quad   0x8000000000000000
    .size spark_rkupdate, .-spark_rkupdate
