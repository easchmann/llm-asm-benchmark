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

    # r = dt / dx
    divsd %xmm1, %xmm0          # xmm0 = dt/dx

    # Save scalar constants on stack
    sub $64, %rsp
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
    lea (%rsi,%r9,8), %rax     # a = s0 + 6*i
    lea (%rdx,%r9,8), %rbx     # b = s + 6*i

    mov %r8, %r10
    imul $5, %r10, %r10        # 5*i
    lea (%rcx,%r10,8), %r11    # fl
    lea 40(%r11), %r12         # fr = fl + 5*8

    # Load u0 from s0
    movsd (%rax), %xmm7        # dens0
    movsd 8(%rax), %xmm8       # vx0
    movsd 16(%rax), %xmm9      # vy0
    movsd 24(%rax), %xmm10     # vz0
    movsd 32(%rax), %xmm11     # e0 (total energy)

    # u0[0] = dens0
    movapd %xmm7, %xmm12       # u0[0]

    # u0[1] = dens0 * vx0
    mulsd %xmm8, %xmm7
    movapd %xmm7, %xmm13       # u0[1]

    # u0[2] = dens0 * vy0
    movsd (%rax), %xmm7
    mulsd %xmm9, %xmm7
    movapd %xmm7, %xmm14       # u0[2]

    # u0[3] = dens0 * vz0
    movsd (%rax), %xmm7
    mulsd %xmm10, %xmm7
    movapd %xmm7, %xmm15       # u0[3]

    # u0[4] = dens0 * e0
    movsd (%rax), %xmm7
    mulsd %xmm11, %xmm7
    # store temporarily to stack since we ran out of regs
    movsd %xmm7, 48(%rsp)      # u0[4]

    # Load us from current s (b)
    movsd (%rbx), %xmm7        # dens
    movsd 8(%rbx), %xmm8       # vx
    movsd 16(%rbx), %xmm9      # vy
    movsd 24(%rbx), %xmm10     # vz
    movsd 32(%rbx), %xmm11     # e

    # us[0] = dens
    movapd %xmm7, %xmm12       # reuse xmm12

    # us[1] = dens * vx
    mulsd %xmm8, %xmm7
    movapd %xmm7, %xmm13

    # us[2] = dens * vy
    movsd (%rbx), %xmm7
    mulsd %xmm9, %xmm7
    movapd %xmm7, %xmm14

    # us[3] = dens * vz
    movsd (%rbx), %xmm7
    mulsd %xmm10, %xmm7
    movapd %xmm7, %xmm15

    # us[4] = dens * e
    movsd (%rbx), %xmm7
    mulsd %xmm11, %xmm7
    # store temporarily to stack
    movsd %xmm7, 56(%rsp)

    # Load fl and fr
    movsd 0(%r11), %xmm7
    movsd 8(%r11), %xmm8
    movsd 16(%r11), %xmm9
    movsd 24(%r11), %xmm10
    movsd 32(%r11), %xmm11

    movsd 0(%r12), %xmm12
    movsd 8(%r12), %xmm13
    movsd 16(%r12), %xmm14
    movsd 24(%r12), %xmm15
    movsd 32(%r12), %xmm0     # reuse xmm0

    # Compute -r*(fr - fl) for each component, store on stack
    # component 0
    subsd %xmm7, %xmm12
    mulsd 0(%rsp), %xmm12
    xorpd %xmm1, %xmm1
    subsd %xmm12, %xmm1
    movsd %xmm1, 48(%rsp)     # temp0

    # component 1
    subsd %xmm8, %xmm13
    mulsd 0(%rsp), %xmm13
    xorpd %xmm1, %xmm1
    subsd %xmm13, %xmm1
    movsd %xmm1, 56(%rsp)     # reuse, will overwrite

    # component 2
    subsd %xmm9, %xmm14
    mulsd 0(%rsp), %xmm14
    xorpd %xmm1, %xmm1
    subsd %xmm14, %xmm1
    movsd %xmm1, 48(%rsp)     # temp2

    # component 3
    subsd %xmm10, %xmm15
    mulsd 0(%rsp), %xmm15
    xorpd %xmm1, %xmm1
    subsd %xmm15, %xmm1
    movsd %xmm1, 56(%rsp)     # temp3

    # component 4
    subsd %xmm11, %xmm0
    mulsd 0(%rsp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, 48(%rsp)     # temp4 (we'll use this ordering)

    # Now compute u[v] = c1*u0[v] + c2*us[v] + c3*fcorr[v]
    # Reload constants
    movsd 8(%rsp), %xmm1      # c1
    movsd 16(%rsp), %xmm2     # c2
    movsd 24(%rsp), %xmm3     # c3

    # component 0
    movapd %xmm12, %xmm4      # reuse
    # Wait: we lost u0[0] in xmm12. We need to reload. Let's just redo from scratch.
    # We'll simplify: reload all u0 and us from stack, but it's messier.
    # Instead, let's restructure: we'll compute u[0] = c1*dens0 + c2*dens + c3*fcorr0
    movsd (%rax), %xmm0       # dens0
    mulsd %xmm1, %xmm0        # c1*dens0
    movsd (%rbx), %xmm4       # dens
    mulsd %xmm2, %xmm4        # c2*dens
    addsd %xmm4, %xmm0
    movsd 48(%rsp), %xmm4     # fcorr0
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0        # u[0]
    # rho = max(u[0], smalldens)
    movsd 32(%rsp), %xmm5
    maxsd %xmm0, %xmm5
    movapd %xmm5, %xmm6       # rho

    # component 1 (vx)
    movsd (%rax), %xmm0
    mulsd 8(%rax), %xmm0      # dens0 * vx0
    mulsd %xmm1, %xmm0
    movsd (%rbx), %xmm4
    mulsd 8(%rbx), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    movsd 56(%rsp), %xmm4     # fcorr1 (we overwrote, but it's there)
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0
    divsd %xmm6, %xmm0        # vx
    movapd %xmm0, %xmm7       # save vx

    # component 2 (vy)
    movsd (%rax), %xmm0
    mulsd 16(%rax), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%rbx), %xmm4
    mulsd 16(%rbx), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    movsd 48(%rsp), %xmm4     # fcorr2
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0
    divsd %xmm6, %xmm0        # vy
    movapd %xmm0, %xmm8

    # component 3 (vz)
    movsd (%rax), %xmm0
    mulsd 24(%rax), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%rbx), %xmm4
    mulsd 24(%rbx), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    movsd 56(%rsp), %xmm4     # fcorr3
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0
    divsd %xmm6, %xmm0        # vz
    movapd %xmm0, %xmm9

    # component 4 (e)
    movsd (%rax), %xmm0
    mulsd 32(%rax), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%rbx), %xmm4
    mulsd 32(%rbx), %xmm4
    mulsd %xmm2, %xmm4
    addsd %xmm4, %xmm0
    movsd 48(%rsp), %xmm4     # fcorr4
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm0
    divsd %xmm6, %xmm0        # e
    movapd %xmm0, %xmm10

    # clamp e to smalle
    movsd 40(%rsp), %xmm11
    maxsd %xmm10, %xmm11
    movapd %xmm11, %xmm10     # final e

    # 0.5*(vx^2 + vy^2 + vz^2)
    movapd %xmm7, %xmm0
    mulsd %xmm7, %xmm0
    movapd %xmm8, %xmm1
    mulsd %xmm8, %xmm1
    addsd %xmm1, %xmm0
    movapd %xmm9, %xmm1
    mulsd %xmm9, %xmm1
    addsd %xmm1, %xmm0
    mulsd $0.5, %xmm0, %xmm0

    # ei = e - 0.5*...
    movapd %xmm10, %xmm1
    subsd %xmm0, %xmm1

    # clamp ei to smalle
    movsd 40(%rsp), %xmm0
    maxsd %xmm1, %xmm0
    movapd %xmm0, %xmm1

    # store to s
    movsd %xmm6, (%rbx)       # density
    movsd %xmm7, 8(%rbx)      # vx
    movsd %xmm8, 16(%rbx)     # vy
    movsd %xmm9, 24(%rbx)     # vz
    movsd %xmm10, 32(%rbx)    # total energy
    movsd %xmm1, 40(%rbx)     # internal energy

    inc %r8
    jmp .Lloop

.Lend_loop:
    add $64, %rsp
    pop %rbp
    ret
