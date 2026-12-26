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

    # Prologue
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $56, %rsp

    # Save vector constants to stack
    vmovsd %xmm0, -8(%rbp)   # dt
    vmovsd %xmm1, -16(%rbp)  # dx
    vmovsd %xmm2, -24(%rbp)  # c1
    vmovsd %xmm3, -32(%rbp)  # c2
    vmovsd %xmm4, -40(%rbp)  # c3
    vmovsd %xmm5, -48(%rbp)  # smalldens
    vmovsd %xmm6, -56(%rbp)  # smalle

    # r = dt / dx
    vmovsd -8(%rbp), %xmm0
    vdivsd -16(%rbp), %xmm0, %xmm0
    vmovsd %xmm0, -64(%rbp)  # r (spill)

    # Loop counter i = 0
    xorl %eax, %eax
    testq %rdi, %rdi
    jle .Lend

.Lloop:
    # a = s0 + 6*i
    leaq (%rsi,%rax,8), %r8   # s0 + i*8 (already doubled since 6 doubles = 48 bytes, but here i*8 scales for addresses in double units)
    # Actually, we need scale 6 doubles per cell: 6*8 = 48 bytes. But array indexing with scale: s0 + 6*i doubles => s0 + i*48 bytes.
    # So we must multiply i by 6 before addressing.
    movq %rax, %r9
    imulq $6, %r9
    leaq (%rsi,%r9,8), %r8    # s0 + 6*i*8 = s0 + 48*i
    leaq (%rdx,%r9,8), %r10   # s   + 48*i

    # fl = flux + 5*i
    leaq (%rcx,%rax,5), %r11  # flux + 5*i (note: 5 doubles per face => 40 bytes, but here scale=8 so just use same trick)
    leaq (%rcx,%rax,5), %r12
    addq $5, %r12             # fr = flux + 5*(i+1)

    # Load u0 (from a)
    vmovupd 0(%r8), %ymm7     # a[0..3] dens, vx, vy, vz
    # We need u0[0]=dens, u0[1]=dens*vx, u0[2]=dens*vy, u0[3]=dens*vz, u0[4]=dens*ENER
    vmovapd %ymm7, %ymm8      # copy
    vpermilpd $0x00, %ymm7, %ymm9 # broadcast dens to ymm9 (will fix later)

    # Use scalar approach for clarity: compute each component one by one
    vmovsd 0(%r8), %xmm10     # dens
    vmovsd 8(%r8), %xmm11     # vx
    vmulpd %xmm10, %xmm11, %xmm12  # dens*vx
    vmovsd 16(%r8), %xmm11
    vmulpd %xmm10, %xmm11, %xmm13
    vmovsd 24(%r8), %xmm11
    vmulpd %xmm10, %xmm11, %xmm14
    vmovsd 32(%r8), %xmm11
    vmulpd %xmm10, %xmm11, %xmm15

    # Store u0[0..4] to stack
    subq $80, %rsp
    vmovsd %xmm10, 0(%rsp)
    vmovsd %xmm12, 8(%rsp)
    vmovsd %xmm13, 16(%rsp)
    vmovsd %xmm14, 24(%rsp)
    vmovsd %xmm15, 32(%rsp)

    # Load us from b (s array)
    vmovsd 0(%r10), %xmm10    # b dens
    vmovsd 8(%r10), %xmm11    # b vx
    vmulpd %xmm10, %xmm11, %xmm12
    vmovsd 16(%r10), %xmm11
    vmulpd %xmm10, %xmm11, %xmm13
    vmovsd 24(%r10), %xmm11
    vmulpd %xmm10, %xmm11, %xmm14
    vmovsd 32(%r10), %xmm11
    vmulpd %xmm10, %xmm11, %xmm15

    vmovsd %xmm10, 40(%rsp)
    vmovsd %xmm12, 48(%rsp)
    vmovsd %xmm13, 56(%rsp)
    vmovsd %xmm14, 64(%rsp)
    vmovsd %xmm15, 72(%rsp)

    # Load r = dt/dx
    vmovsd -64(%rbp), %xmm0

    # For v in 0..4:
    xorl %ebx, %ebx
.Lvloop:
    # u0[v] = stack[0+v*8]
    vmovsd (%rsp,%rbx,8), %xmm7
    # us[v] = stack[40+v*8]
    vmovsd 40(%rsp,%rbx,8), %xmm8
    # fr[v] - fl[v]
    vmovsd (%r12,%rbx,8), %xmm9
    vmovsd (%r11,%rbx,8), %xmm10
    vsubsd %xmm10, %xmm9, %xmm9
    # -r * (fr - fl)
    vmulpd -64(%rbp), %xmm9, %xmm9
    vxorpd %xmm0, %xmm0, %xmm0   # clear sign
    vsubpd %xmm9, %xmm0, %xmm9
    # c3 * that
    vmovsd -40(%rbp), %xmm11
    vmulsd %xmm11, %xmm9, %xmm9
    # c1*u0[v] + c2*us[v] + that
    vmovsd -24(%rbp), %xmm12
    vmulsd %xmm12, %xmm7, %xmm7
    vmovsd -32(%rbp), %xmm12
    vmulsd %xmm12, %xmm8, %xmm8
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm9, %xmm7, %xmm7
    vmovsd %xmm7, (%rsp,%rbx,8)   # store back to u[0..4] (reuse stack)

    inc %ebx
    cmpl $5, %ebx
    jl .Lvloop

    # compute rho = max(u0, smalldens)
    vmovsd 0(%rsp), %xmm0
    vmovsd -48(%rbp), %xmm1
    vucomisd %xmm1, %xmm0
    ja .Ldens_ok
    vmovaps %xmm1, %xmm0
.Ldens_ok:
    # store rho to s[DENS]
    vmovsd %xmm0, 0(%r10)

    # vx = u[1]/rho etc.
    vmovsd 8(%rsp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, 8(%r10)
    vmovsd 16(%rsp), %xmm2
    vdivsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, 16(%r10)
    vmovsd 24(%rsp), %xmm3
    vdivsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, 24(%r10)

    # e = u[4]/rho
    vmovsd 32(%rsp), %xmm4
    vdivsd %xmm0, %xmm4, %xmm4
    # e = max(e, smalle)
    vmovsd -56(%rbp), %xmm5
    vucomisd %xmm5, %xmm4
    ja .Le_ok
    vmovaps %xmm5, %xmm4
.Le_ok:
    vmovsd %xmm4, 32(%r10)

    # ei = e - 0.5*(vx^2+vy^2+vz^2)
    vmovsd 8(%r10), %xmm6
    vmulsd %xmm6, %xmm6, %xmm6
    vmovsd 16(%r10), %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmovsd 24(%r10), %xmm7
    vmulsd %xmm7, %xmm7, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6
    vmulsd .Lhalf(%rip), %xmm6, %xmm6
    vsubsd %xmm6, %xmm4, %xmm6
    # max(ei, smalle)
    vmovsd -56(%rbp), %xmm7
    vucomisd %xmm7, %xmm6
    ja .Lei_ok
    vmovaps %xmm7, %xmm6
.Lei_ok:
    vmovsd %xmm6, 40(%r10)

    addq $80, %rsp   # restore stack for this iteration

    # Next i
    incq %rax
    cmpq %rdi, %rax
    jl .Lloop

.Lend:
    # Epilogue
    addq $56, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %r11
    popq %r10
    popq %rbx
    popq %rbp
    ret

.section .rodata
.Lhalf: .double 0.5
