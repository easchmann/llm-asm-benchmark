.text
.globl spark_rkupdate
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

    push %rbp
    mov %rsp, %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $128, %rsp

    # r = dt / dx
    divsd %xmm1, %xmm0          # xmm0 = dt/dx

    # Save constants on stack
    movsd %xmm0, 0(%rsp)       # r
    movsd %xmm2, 8(%rsp)       # c1
    movsd %xmm3, 16(%rsp)      # c2
    movsd %xmm4, 24(%rsp)      # c3
    movsd %xmm5, 32(%rsp)      # smalldens
    movsd %xmm6, 40(%rsp)      # smalle

    xor %r8, %r8               # i = 0

.Lloop:
    cmp %rdi, %r8
    jge .Lend_loop

    # compute pointers
    mov %r8, %r9
    imul $6, %r9, %r9          # 6*i
    lea (%rsi,%r9,8), %r10     # a = s0 + 6*i
    lea (%rdx,%r9,8), %r11     # b = s + 6*i

    mov %r8, %r12
    imul $5, %r12, %r12        # 5*i
    lea (%rcx,%r12,8), %r13    # fl = flux + 5*i
    lea 40(%r13), %r14         # fr = fl + 5*8

    # Compute u0: a[DENS], a[DENS]*a[VELX], a[DENS]*a[VELY], a[DENS]*a[VELZ], a[DENS]*a[ENER]
    movsd (%r10), %xmm7        # a[DENS]
    movsd 8(%r10), %xmm8       # a[VELX]
    movsd 16(%r10), %xmm9      # a[VELY]
    movsd 24(%r10), %xmm10     # a[VELZ]
    movsd 32(%r10), %xmm11     # a[ENER]

    # u0[0] = xmm7, u0[1] = xmm7*xmm8, etc.
    movsd %xmm7, 48(%rsp)
    movapd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 56(%rsp)
    movapd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 64(%rsp)
    movapd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 72(%rsp)
    movapd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 80(%rsp)

    # Compute us: b[DENS], b[DENS]*b[VELX], ...
    movsd (%r11), %xmm7
    movsd 8(%r11), %xmm8
    movsd 16(%r11), %xmm9
    movsd 24(%r11), %xmm10
    movsd 32(%r11), %xmm11

    movsd %xmm7, 88(%rsp)
    movapd %xmm7, %xmm12
    mulsd %xmm8, %xmm12
    movsd %xmm12, 96(%rsp)
    movapd %xmm7, %xmm12
    mulsd %xmm9, %xmm12
    movsd %xmm12, 104(%rsp)
    movapd %xmm7, %xmm12
    mulsd %xmm10, %xmm12
    movsd %xmm12, 112(%rsp)
    movapd %xmm7, %xmm12
    mulsd %xmm11, %xmm12
    movsd %xmm12, 120(%rsp)

    # Compute for each v: corr[v] = -r*(fr[v]-fl[v])
    movsd 0(%r13), %xmm7
    movsd 8(%r13), %xmm8
    movsd 16(%r13), %xmm9
    movsd 24(%r13), %xmm10
    movsd 32(%r13), %xmm11

    movsd 0(%r14), %xmm12
    movsd 8(%r14), %xmm13
    movsd 16(%r14), %xmm14
    movsd 24(%r14), %xmm15
    movsd 32(%r14), %xmm0

    # corr[0] = -r*(fr0-fl0)
    subsd %xmm7, %xmm12
    mulsd 0(%rsp), %xmm12
    xorpd %xmm1, %xmm1
    subsd %xmm12, %xmm1
    movsd %xmm1, 48(%rsp)     # reuse u0 slot

    # corr[1] = -r*(fr1-fl1)
    subsd %xmm8, %xmm13
    mulsd 0(%rsp), %xmm13
    xorpd %xmm1, %xmm1
    subsd %xmm13, %xmm1
    movsd %xmm1, 56(%rsp)

    # corr[2]
    subsd %xmm9, %xmm14
    mulsd 0(%rsp), %xmm14
    xorpd %xmm1, %xmm1
    subsd %xmm14, %xmm1
    movsd %xmm1, 64(%rsp)

    # corr[3]
    subsd %xmm10, %xmm15
    mulsd 0(%rsp), %xmm15
    xorpd %xmm1, %xmm1
    subsd %xmm15, %xmm1
    movsd %xmm1, 72(%rsp)

    # corr[4]
    subsd %xmm11, %xmm0
    mulsd 0(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 80(%rsp)

    # Now compute u[v] = c1*u0[v] + c2*us[v] + c3*corr[v]
    # We'll compute in xmm registers directly

    # u[0]
    movsd 48(%rsp), %xmm0     # corr[0]
    mulsd 24(%rsp), %xmm0     # * c3
    movsd 48(%rsp), %xmm1     # u0[0]
    mulsd 8(%rsp), %xmm1      # * c1
    addsd %xmm1, %xmm0
    movsd 88(%rsp), %xmm1     # us[0]
    mulsd 16(%rsp), %xmm1     # * c2
    addsd %xmm1, %xmm0        # u[0]

    # rho = max(u[0], smalldens)
    movapd %xmm0, %xmm12
    movsd 32(%rsp), %xmm13
    maxsd %xmm13, %xmm12      # rho

    # u[1]
    movsd 56(%rsp), %xmm0     # corr[1]
    mulsd 24(%rsp), %xmm0
    movsd 56(%rsp), %xmm1     # u0[1]
    mulsd 8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 96(%rsp), %xmm1     # us[1]
    mulsd 16(%rsp), %xmm1
    addsd %xmm1, %xmm0        # u[1]

    # vx = u[1]/rho
    divsd %xmm12, %xmm0       # vx
    movapd %xmm0, %xmm7       # save vx

    # u[2]
    movsd 64(%rsp), %xmm0     # corr[2]
    mulsd 24(%rsp), %xmm0
    movsd 64(%rsp), %xmm1     # u0[2]
    mulsd 8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 104(%rsp), %xmm1    # us[2]
    mulsd 16(%rsp), %xmm1
    addsd %xmm1, %xmm0        # u[2]

    divsd %xmm12, %xmm0       # vy
    movapd %xmm0, %xmm8       # save vy

    # u[3]
    movsd 72(%rsp), %xmm0     # corr[3]
    mulsd 24(%rsp), %xmm0
    movsd 72(%rsp), %xmm1     # u0[3]
    mulsd 8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 112(%rsp), %xmm1    # us[3]
    mulsd 16(%rsp), %xmm1
    addsd %xmm1, %xmm0        # u[3]

    divsd %xmm12, %xmm0       # vz
    movapd %xmm0, %xmm9       # save vz

    # u[4]
    movsd 80(%rsp), %xmm0     # corr[4]
    mulsd 24(%rsp), %xmm0
    movsd 80(%rsp), %xmm1     # u0[4]
    mulsd 8(%rsp), %xmm1
    addsd %xmm1, %xmm0
    movsd 120(%rsp), %xmm1    # us[4]
    mulsd 16(%rsp), %xmm1
    addsd %xmm1, %xmm0        # u[4]

    divsd %xmm12, %xmm0       # e
    movapd %xmm0, %xmm10      # save e

    # clamp e to smalle
    movsd 40(%rsp), %xmm11
    maxsd %xmm11, %xmm10

    # Compute ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movapd %xmm7, %xmm0
    mulsd %xmm7, %xmm0
    movapd %xmm8, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movapd %xmm9, %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    mulsd .Lhalf(%rip), %xmm0
    movapd %xmm10, %xmm1
    subsd %xmm0, %xmm1        # ei

    # clamp ei to smalle
    movsd 40(%rsp), %xmm0
    maxsd %xmm1, %xmm0        # final ei

    # Store results
    movsd %xmm12, (%r11)      # density
    movsd %xmm7, 8(%r11)      # vx
    movsd %xmm8, 16(%r11)     # vy
    movsd %xmm9, 24(%r11)     # vz
    movsd %xmm10, 32(%r11)    # total energy
    movsd %xmm0, 40(%r11)     # internal energy

    inc %r8
    jmp .Lloop

.Lend_loop:
    add $128, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

    .section .rodata
.Lhalf:
    .double 0.5
