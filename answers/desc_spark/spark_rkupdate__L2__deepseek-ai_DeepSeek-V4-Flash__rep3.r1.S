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
    sub    $64, %rsp

    # Save constants in stack
    vmovsd  %xmm4, 32(%rsp)    # c3
    vmovsd  %xmm5, 16(%rsp)    # smalldens
    vmovsd  %xmm6, 48(%rsp)    # smalle

    # Compute theta = c3 * dt
    vmulsd  %xmm4, %xmm0, %xmm7  # theta = c3*dt

    # Save coefficients
    vmovsd  %xmm2, 0(%rsp)     # c1
    vmovsd  %xmm3, 8(%rsp)     # c2

    # Compute 1/dx
    movsd   %xmm1, %xmm10
    movsd   %xmm10, %xmm11
    vdivsd  %xmm11, %xmm10, %xmm10  # 1/dx (this will be infinity if dx=0, but dx>0)
    # Actually compute correctly: 1.0/dx
    movsd   %xmm1, %xmm11
    movsd   %xmm11, %xmm12
    vdivsd  %xmm11, %xmm12, %xmm12  # 1.0/dx (using 1.0 from itself)
    # Better: load 1.0 constant
    movsd   .Lone(%rip), %xmm11
    vdivsd  %xmm1, %xmm11, %xmm10   # 1/dx

    # theta/dx
    vmulsd  %xmm7, %xmm10, %xmm7    # theta/dx

    # Loop over cells
    xor    %r8, %r8        # i = 0
    mov    %rdi, %r9       # n
    test   %r9, %r9
    jle    .done

.cell_loop:
    # Cell i: index = 6*i
    mov    %r8, %rax
    imul   $6, %rax, %rax
    lea    (%rsi,%rax,8), %r10   # s0 + 6*i*8
    lea    (%rdx,%rax,8), %r11   # s  + 6*i*8

    # Load s0 values
    movsd   (%r10), %xmm0        # rho0
    movsd   8(%r10), %xmm1       # vx0
    movsd   16(%r10), %xmm2      # vy0
    movsd   24(%r10), %xmm3      # vz0
    movsd   32(%r10), %xmm4      # q0

    # Load s values
    movsd   (%r11), %xmm5        # rho_s
    movsd   8(%r11), %xmm6       # vx_s
    movsd   16(%r11), %xmm7      # vy_s
    movsd   24(%r11), %xmm8      # vz_s
    movsd   32(%r11), %xmm9      # q_s

    # Compute U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0)
    movsd   %xmm0, %xmm10        # rho0
    movsd   %xmm1, %xmm11
    vmulsd  %xmm0, %xmm11, %xmm11 # rho0*vx0
    movsd   %xmm2, %xmm12
    vmulsd  %xmm0, %xmm12, %xmm12 # rho0*vy0
    movsd   %xmm3, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13 # rho0*vz0
    movsd   %xmm4, %xmm14
    vmulsd  %xmm0, %xmm14, %xmm14 # rho0*q0

    # Compute Us = (rho_s, rho_s*vx_s, rho_s*vy_s, rho_s*vz_s, rho_s*q_s)
    movsd   %xmm5, %xmm15        # rho_s
    movsd   %xmm6, %xmm16
    vmulsd  %xmm5, %xmm16, %xmm16 # rho_s*vx_s
    movsd   %xmm7, %xmm17
    vmulsd  %xmm5, %xmm17, %xmm17 # rho_s*vy_s
    movsd   %xmm8, %xmm18
    vmulsd  %xmm5, %xmm18, %xmm18 # rho_s*vz_s
    movsd   %xmm9, %xmm19
    vmulsd  %xmm5, %xmm19, %xmm19 # rho_s*q_s

    # Face indices: left = i, right = i+1
    mov    %r8, %rax
    imul   $5, %rax, %rax
    lea    (%rcx,%rax,8), %r12    # flux + 5*i*8
    lea    40(%r12), %r13         # flux + 5*(i+1)*8

    # Load flux components
    movsd   (%r12), %xmm0         # F+[0]
    movsd   8(%r12), %xmm1        # F+[1]
    movsd   16(%r12), %xmm2       # F+[2]
    movsd   24(%r12), %xmm3       # F+[3]
    movsd   32(%r12), %xmm4       # F+[4]

    movsd   (%r13), %xmm5         # F-[0]
    movsd   8(%r13), %xmm6        # F-[1]
    movsd   16(%r13), %xmm7       # F-[2]
    movsd   24(%r13), %xmm8       # F-[3]
    movsd   32(%r13), %xmm9       # F-[4]

    # Compute diff = F+ - F-
    movsd   %xmm0, %xmm20
    subsd   %xmm5, %xmm20         # diff[0]
    movsd   %xmm1, %xmm21
    subsd   %xmm6, %xmm21         # diff[1]
    movsd   %xmm2, %xmm22
    subsd   %xmm7, %xmm22         # diff[2]
    movsd   %xmm3, %xmm23
    subsd   %xmm8, %xmm23         # diff[3]
    movsd   %xmm4, %xmm24
    subsd   %xmm9, %xmm24         # diff[4]

    # Scale by -theta/dx
    movsd   %xmm7, %xmm30         # theta/dx
    xorpd   %xmm31, %xmm31
    subsd   %xmm30, %xmm31        # -theta/dx

    vmulsd  %xmm31, %xmm20, %xmm20
    vmulsd  %xmm31, %xmm21, %xmm21
    vmulsd  %xmm31, %xmm22, %xmm22
    vmulsd  %xmm31, %xmm23, %xmm23
    vmulsd  %xmm31, %xmm24, %xmm24

    # Load a and b from stack
    movsd   0(%rsp), %xmm30       # a = c1
    movsd   8(%rsp), %xmm31       # b = c2

    # Compute U = a*U0 + b*Us + theta*(-DF)
    # Component 0: rho
    movsd   %xmm10, %xmm0
    vmulsd  %xmm30, %xmm0, %xmm0  # a*rho0
    movsd   %xmm15, %xmm1
    vmulsd  %xmm31, %xmm1, %xmm1  # b*rho_s
    addsd   %xmm0, %xmm1
    addsd   %xmm20, %xmm1         # + diff[0]

    # Component 1: mx
    movsd   %xmm11, %xmm2
    vmulsd  %xmm30, %xmm2, %xmm2  # a*rho0*vx0
    movsd   %xmm16, %xmm3
    vmulsd  %xmm31, %xmm3, %xmm3  # b*rho_s*vx_s
    addsd   %xmm2, %xmm3
    addsd   %xmm21, %xmm3         # + diff[1]

    # Component 2: my
    movsd   %xmm12, %xmm4
    vmulsd  %xmm30, %xmm4, %xmm4  # a*rho0*vy0
    movsd   %xmm17, %xmm5
    vmulsd  %xmm31, %xmm5, %xmm5  # b*rho_s*vy_s
    addsd   %xmm4, %xmm5
    addsd   %xmm22, %xmm5         # + diff[2]

    # Component 3: mz
    movsd   %xmm13, %xmm6
    vmulsd  %xmm30, %xmm6, %xmm6  # a*rho0*vz0
    movsd   %xmm18, %xmm7
    vmulsd  %xmm31, %xmm7, %xmm7  # b*rho_s*vz_s
    addsd   %xmm6, %xmm7
    addsd   %xmm23, %xmm7         # + diff[3]

    # Component 4: E
    movsd   %xmm14, %xmm8
    vmulsd  %xmm30, %xmm8, %xmm8  # a*rho0*q0
    movsd   %xmm19, %xmm9
    vmulsd  %xmm31, %xmm9, %xmm9  # b*rho_s*q_s
    addsd   %xmm8, %xmm9
    addsd   %xmm24, %xmm9         # + diff[4]

    # Now have: xmm1=rho~, xmm3=mx~, xmm5=my~, xmm7=mz~, xmm9=E~
    # rho+ = max(rho~, rho_min)
    movsd   16(%rsp), %xmm10      # rho_min
    maxsd   %xmm10, %xmm1         # rho+

    # u+ = m~/rho+
    divsd   %xmm1, %xmm3          # vx+
    divsd   %xmm1, %xmm5          # vy+
    divsd   %xmm1, %xmm7          # vz+

    # q+ = max(e_min, E~/rho+)
    movsd   48(%rsp), %xmm10      # e_min
    divsd   %xmm1, %xmm9          # E~/rho+
    maxsd   %xmm10, %xmm9         # q+

    # k+ = 0.5*(vx^2+vy^2+vz^2)
    movsd   %xmm3, %xmm11
    mulsd   %xmm3, %xmm11         # vx^2
    movsd   %xmm5, %xmm12
    mulsd   %xmm5, %xmm12         # vy^2
    addsd   %xmm11, %xmm12
    movsd   %xmm7, %xmm13
    mulsd   %xmm7, %xmm13         # vz^2
    addsd   %xmm12, %xmm13
    movsd   .Lhalf(%rip), %xmm11
    mulsd   %xmm11, %xmm13        # k+

    # e+ = max(e_min, q+ - k+)
    movsd   %xmm9, %xmm12
    subsd   %xmm13, %xmm12        # q+ - k+
    maxsd   %xmm10, %xmm12        # e+

    # Store results
    movsd   %xmm1, (%r11)         # rho+
    movsd   %xmm3, 8(%r11)        # vx+
    movsd   %xmm5, 16(%r11)       # vy+
    movsd   %xmm7, 24(%r11)       # vz+
    movsd   %xmm9, 32(%r11)       # q+
    movsd   %xmm12, 40(%r11)      # e+

    inc    %r8
    cmp    %r9, %r8
    jl     .cell_loop

.done:
    add    $64, %rsp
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
    .size spark_rkupdate, .-spark_rkupdate
