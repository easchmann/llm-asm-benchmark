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
    sub    $80, %rsp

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
    jle    .done

.cell_loop:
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

    # Load s values
    movsd   (%r11), %xmm5        # rho_s
    movsd   8(%r11), %xmm6       # vx_s
    movsd   16(%r11), %xmm7      # vy_s
    movsd   24(%r11), %xmm8      # vz_s
    movsd   32(%r11), %xmm9      # q_s

    # Compute U0 components (store on stack)
    mulsd   %xmm0, %xmm1         # rho0*vx0
    mulsd   %xmm0, %xmm2         # rho0*vy0
    mulsd   %xmm0, %xmm3         # rho0*vz0
    mulsd   %xmm0, %xmm4         # rho0*q0
    movsd   %xmm0, 48(%rsp)      # save rho0
    movsd   %xmm1, 56(%rsp)      # save mx0
    movsd   %xmm2, 64(%rsp)      # save my0
    movsd   %xmm3, 72(%rsp)      # save mz0
    movsd   %xmm4, 56(%rsp)      # overwritten - need more space
    # Oops, need 80 bytes total. Let's use different offsets

    # Actually let me just store all 5 U0 components on stack
    # Reuse: 48(%rsp)=rho0, 56(%rsp)=mx0, 64(%rsp)=my0, 72(%rsp)=mz0, 80(%rsp)=E0
    # But we only allocated 80 bytes, so let's use:
    # 0-7: c1, 8-15: c2, 16-23: c3, 24-31: smalldens, 32-39: smalle, 40-47: theta/dx
    # 48-55: rho0, 56-63: mx0, 64-71: my0, 72-79: mz0, and E0 we can put in 80-87 but that's out of bounds
    
    # Let me restructure with better stack allocation
    # This is getting too complicated. Let me just use registers more carefully.

    # Simple approach: compute everything in registers without heavy stack usage
    # Use xmm0-xmm15 for all computation, no xmm16+

    # At this point:
    # xmm0=rho0, xmm1=mx0, xmm2=my0, xmm3=mz0, xmm4=E0
    # xmm5=rho_s, xmm6=mx_s, xmm7=my_s, xmm8=mz_s, xmm9=E_s

    # Load a and b
    movsd   0(%rsp), %xmm10      # a = c1
    movsd   8(%rsp), %xmm11      # b = c2

    # Compute a*U0
    mulsd   %xmm10, %xmm0        # a*rho0
    mulsd   %xmm10, %xmm1        # a*mx0
    mulsd   %xmm10, %xmm2        # a*my0
    mulsd   %xmm10, %xmm3        # a*mz0
    mulsd   %xmm10, %xmm4        # a*E0

    # Compute b*Us and add
    mulsd   %xmm11, %xmm5        # b*rho_s
    mulsd   %xmm11, %xmm6        # b*mx_s
    mulsd   %xmm11, %xmm7        # b*my_s
    mulsd   %xmm11, %xmm8        # b*mz_s
    mulsd   %xmm11, %xmm9        # b*E_s

    addsd   %xmm5, %xmm0         # rho = a*rho0 + b*rho_s
    addsd   %xmm6, %xmm1         # mx = a*mx0 + b*mx_s
    addsd   %xmm7, %xmm2         # my = a*my0 + b*my_s
    addsd   %xmm8, %xmm3         # mz = a*mz0 + b*mz_s
    addsd   %xmm9, %xmm4         # E  = a*E0 + b*E_s

    # Now handle fluxes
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
    jl     .cell_loop

.done:
    add    $80, %rsp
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
