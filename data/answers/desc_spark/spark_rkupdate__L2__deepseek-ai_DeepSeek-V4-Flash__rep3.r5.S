    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # Arguments:
    #   rdi = n
    #   rsi = s0
    #   rdx = s
    #   rcx = flux
    #   xmm0 = dt
    #   xmm1 = dx
    #   xmm2 = c1
    #   xmm3 = c2
    #   xmm4 = c3
    #   xmm5 = smalldens
    #   xmm6 = smalle

    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $96, %rsp

    # Save constants
    movsd   %xmm2, 0(%rsp)      # c1
    movsd   %xmm3, 8(%rsp)      # c2
    movsd   %xmm4, 16(%rsp)     # c3
    movsd   %xmm5, 24(%rsp)     # smalldens
    movsd   %xmm6, 32(%rsp)     # smalle

    # Compute theta/dx
    mulsd   %xmm4, %xmm0        # theta = c3*dt
    movsd   .Lone(%rip), %xmm7
    divsd   %xmm1, %xmm7        # 1/dx
    mulsd   %xmm0, %xmm7        # theta/dx
    movsd   %xmm7, 40(%rsp)     # save theta/dx

    # Loop over cells
    xor    %r8, %r8             # i = 0
    mov    %rdi, %r9            # n
    test   %r9, %r9
    jle    .Ldone

.Lcell_loop:
    # Cell i: index = 6*i
    mov    %r8, %rax
    imul   $6, %rax, %rax
    lea    (%rsi,%rax,8), %r10  # s0 + 6*i*8
    lea    (%rdx,%rax,8), %r11  # s  + 6*i*8

    # Load s0 values
    movsd   (%r10), %xmm0        # rho0
    movsd   8(%r10), %xmm1       # vx0
    movsd   16(%r10), %xmm2      # vy0
    movsd   24(%r10), %xmm3      # vz0
    movsd   32(%r10), %xmm4      # q0

    # Load s values (m = rho * v)
    movsd   (%r11), %xmm5        # rho_s
    movsd   8(%r11), %xmm6       # vx_s
    movsd   16(%r11), %xmm7      # vy_s
    movsd   24(%r11), %xmm8      # vz_s
    movsd   32(%r11), %xmm9      # q_s

    # Compute U0 components: rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0
    movsd   %xmm0, 48(%rsp)      # save rho0
    movsd   %xmm1, 56(%rsp)      # save vx0
    movsd   %xmm2, 64(%rsp)      # save vy0
    movsd   %xmm3, 72(%rsp)      # save vz0

    mulsd   %xmm0, %xmm1         # rho0*vx0
    mulsd   %xmm0, %xmm2         # rho0*vy0
    mulsd   %xmm0, %xmm3         # rho0*vz0
    mulsd   %xmm0, %xmm4         # rho0*q0
    movsd   %xmm1, 80(%rsp)      # mx0
    movsd   %xmm2, 88(%rsp)      # my0
    movsd   %xmm3, 56(%rsp)      # mz0 (reuse vx0 slot)
    movsd   %xmm4, 64(%rsp)      # E0  (reuse vy0 slot)

    # Now compute Us components: rho_s, rho_s*vx_s, etc.
    movsd   %xmm5, %xmm0         # rho_s
    movsd   %xmm6, %xmm1         # vx_s
    movsd   %xmm7, %xmm2         # vy_s
    movsd   %xmm8, %xmm3         # vz_s
    movsd   %xmm9, %xmm4         # q_s

    mulsd   %xmm0, %xmm1         # rho_s*vx_s
    mulsd   %xmm0, %xmm2         # rho_s*vy_s
    mulsd   %xmm0, %xmm3         # rho_s*vz_s
    mulsd   %xmm0, %xmm4         # rho_s*q_s

    # Load a and b
    movsd   0(%rsp), %xmm10      # a = c1
    movsd   8(%rsp), %xmm11      # b = c2

    # Compute a*U0 + b*Us
    # rho:
    movsd   48(%rsp), %xmm12
    mulsd   %xmm10, %xmm12       # a*rho0
    mulsd   %xmm11, %xmm0        # b*rho_s
    addsd   %xmm0, %xmm12        # rho
    movsd   %xmm12, %xmm0

    # mx:
    movsd   80(%rsp), %xmm12
    mulsd   %xmm10, %xmm12       # a*mx0
    mulsd   %xmm11, %xmm1        # b*mx_s
    addsd   %xmm1, %xmm12        # mx
    movsd   %xmm12, %xmm1

    # my:
    movsd   88(%rsp), %xmm12
    mulsd   %xmm10, %xmm12       # a*my0
    mulsd   %xmm11, %xmm2        # b*my_s
    addsd   %xmm2, %xmm12        # my
    movsd   %xmm12, %xmm2

    # mz:
    movsd   56(%rsp), %xmm12
    mulsd   %xmm10, %xmm12       # a*mz0
    mulsd   %xmm11, %xmm3        # b*mz_s
    addsd   %xmm3, %xmm12        # mz
    movsd   %xmm12, %xmm3

    # E:
    movsd   64(%rsp), %xmm12
    mulsd   %xmm10, %xmm12       # a*E0
    mulsd   %xmm11, %xmm4        # b*E_s
    addsd   %xmm4, %xmm12        # E
    movsd   %xmm12, %xmm4

    # Handle fluxes: face i (left) and face i+1 (right)
    mov    %r8, %rax
    imul   $5, %rax, %rax
    lea    (%rcx,%rax,8), %r12   # flux + 5*i*8
    lea    40(%r12), %r13        # flux + 5*(i+1)*8

    # Load left flux
    movsd   (%r12), %xmm5        # FL[0]
    movsd   8(%r12), %xmm6       # FL[1]
    movsd   16(%r12), %xmm7      # FL[2]
    movsd   24(%r12), %xmm8      # FL[3]
    movsd   32(%r12), %xmm9      # FL[4]

    # Load right flux and compute diff
    movsd   (%r13), %xmm10       # FR[0]
    subsd   %xmm5, %xmm10        # diff[0]
    movsd   8(%r13), %xmm11      # FR[1]
    subsd   %xmm6, %xmm11        # diff[1]
    movsd   16(%r13), %xmm12     # FR[2]
    subsd   %xmm7, %xmm12        # diff[2]
    movsd   24(%r13), %xmm13     # FR[3]
    subsd   %xmm8, %xmm13        # diff[3]
    movsd   32(%r13), %xmm14     # FR[4]
    subsd   %xmm9, %xmm14        # diff[4]

    # Multiply by -theta/dx
    movsd   40(%rsp), %xmm15     # theta/dx
    xorpd   %xmm5, %xmm5
    subsd   %xmm15, %xmm5        # -theta/dx
    mulsd   %xmm5, %xmm10
    mulsd   %xmm5, %xmm11
    mulsd   %xmm5, %xmm12
    mulsd   %xmm5, %xmm13
    mulsd   %xmm5, %xmm14

    # Add flux contribution
    addsd   %xmm10, %xmm0        # rho~
    addsd   %xmm11, %xmm1        # mx~
    addsd   %xmm12, %xmm2        # my~
    addsd   %xmm13, %xmm3        # mz~
    addsd   %xmm14, %xmm4        # E~

    # Now: xmm0=rho~, xmm1=mx~, xmm2=my~, xmm3=mz~, xmm4=E~

    # rho+ = max(rho~, rho_min)
    movsd   24(%rsp), %xmm5      # rho_min
    maxsd   %xmm5, %xmm0         # rho+

    # u+ = m~/rho+
    divsd   %xmm0, %xmm1         # vx+
    divsd   %xmm0, %xmm2         # vy+
    divsd   %xmm0, %xmm3         # vz+

    # q+ = max(e_min, E~/rho+)
    movsd   32(%rsp), %xmm5      # e_min
    divsd   %xmm0, %xmm4         # E~/rho+
    maxsd   %xmm5, %xmm4         # q+

    # k+ = 0.5*(vx^2+vy^2+vz^2)
    movsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6         # vx^2
    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7         # vy^2
    addsd   %xmm6, %xmm7
    movsd   %xmm3, %xmm8
    mulsd   %xmm3, %xmm8         # vz^2
    addsd   %xmm7, %xmm8
    movsd   .Lhalf(%rip), %xmm6
    mulsd   %xmm6, %xmm8         # k+

    # e+ = max(e_min, q+ - k+)
    movsd   %xmm4, %xmm6
    subsd   %xmm8, %xmm6         # q+ - k+
    maxsd   %xmm5, %xmm6         # e+

    # Store results
    movsd   %xmm0, (%r11)        # rho+
    movsd   %xmm1, 8(%r11)       # vx+
    movsd   %xmm2, 16(%r11)      # vy+
    movsd   %xmm3, 24(%r11)      # vz+
    movsd   %xmm4, 32(%r11)      # q+
    movsd   %xmm6, 40(%r11)      # e+

    inc    %r8
    cmp    %r9, %r8
    jl     .Lcell_loop

.Ldone:
    add    $96, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .section .rodata
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5
.Lend:
    .size spark_rkupdate, .Lend-spark_rkupdate
