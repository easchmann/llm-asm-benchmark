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

    # Save scalar constants in callee-saved registers (or on stack)
    # We'll just store them on stack for simplicity.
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
    movapd %xmm7, %xmm16       # u0[4]

    # Load us from current s (b)
    movsd (%rbx), %xmm17       # dens
    movsd 8(%rbx), %xmm18      # vx
    movsd 16(%rbx), %xmm19     # vy
    movsd 24(%rbx), %xmm20     # vz
    movsd 32(%rbx), %xmm21     # e

    # us[0] = dens
    movapd %xmm17, %xmm22

    # us[1] = dens * vx
    mulsd %xmm18, %xmm17
    movapd %xmm17, %xmm23

    # us[2] = dens * vy
    movsd (%rbx), %xmm17
    mulsd %xmm19, %xmm17
    movapd %xmm17, %xmm24

    # us[3] = dens * vz
    movsd (%rbx), %xmm17
    mulsd %xmm20, %xmm17
    movapd %xmm17, %xmm25

    # us[4] = dens * e
    movsd (%rbx), %xmm17
    mulsd %xmm21, %xmm17
    movapd %xmm17, %xmm26

    # Load fl and fr
    movsd 0(%r11), %xmm27
    movsd 8(%r11), %xmm28
    movsd 16(%r11), %xmm29
    movsd 24(%r11), %xmm30
    movsd 32(%r11), %xmm31

    movsd 0(%r12), %xmm32
    movsd 8(%r12), %xmm33
    movsd 16(%r12), %xmm34
    movsd 24(%r12), %xmm35
    movsd 32(%r12), %xmm36

    # Compute -r*(fr - fl) for each component
    movapd %xmm32, %xmm37
    subsd %xmm27, %xmm37
    mulsd 0(%rsp), %xmm37
    xorpd %xmm38, %xmm38
    subsd %xmm37, %xmm38       # negate
    movapd %xmm38, %xmm39

    movapd %xmm33, %xmm37
    subsd %xmm28, %xmm37
    mulsd 0(%rsp), %xmm37
    xorpd %xmm38, %xmm38
    subsd %xmm37, %xmm38
    movapd %xmm38, %xmm40

    movapd %xmm34, %xmm37
    subsd %xmm29, %xmm37
    mulsd 0(%rsp), %xmm37
    xorpd %xmm38, %xmm38
    subsd %xmm37, %xmm38
    movapd %xmm38, %xmm41

    movapd %xmm35, %xmm37
    subsd %xmm30, %xmm37
    mulsd 0(%rsp), %xmm37
    xorpd %xmm38, %xmm38
    subsd %xmm37, %xmm38
    movapd %xmm38, %xmm42

    movapd %xmm36, %xmm37
    subsd %xmm31, %xmm37
    mulsd 0(%rsp), %xmm37
    xorpd %xmm38, %xmm38
    subsd %xmm37, %xmm38
    movapd %xmm38, %xmm43

    # u[v] = c1*u0[v] + c2*us[v] + c3*flux_correction[v]
    movsd 8(%rsp), %xmm44      # c1
    movsd 16(%rsp), %xmm45     # c2
    movsd 24(%rsp), %xmm46     # c3

    # component 0
    movapd %xmm12, %xmm47
    mulsd %xmm44, %xmm47
    movapd %xmm22, %xmm48
    mulsd %xmm45, %xmm48
    addsd %xmm48, %xmm47
    movapd %xmm39, %xmm48
    mulsd %xmm46, %xmm48
    addsd %xmm48, %xmm47       # u[0] final

    # rho = max(u[0], smalldens)
    movsd 32(%rsp), %xmm49
    maxsd %xmm47, %xmm49
    movapd %xmm49, %xmm50      # rho

    # component 1 (vx)
    movapd %xmm13, %xmm47
    mulsd %xmm44, %xmm47
    movapd %xmm23, %xmm48
    mulsd %xmm45, %xmm48
    addsd %xmm48, %xmm47
    movapd %xmm40, %xmm48
    mulsd %xmm46, %xmm48
    addsd %xmm48, %xmm47
    divsd %xmm50, %xmm47       # vx
    movapd %xmm47, %xmm51

    # component 2 (vy)
    movapd %xmm14, %xmm47
    mulsd %xmm44, %xmm47
    movapd %xmm24, %xmm48
    mulsd %xmm45, %xmm48
    addsd %xmm48, %xmm47
    movapd %xmm41, %xmm48
    mulsd %xmm46, %xmm48
    addsd %xmm48, %xmm47
    divsd %xmm50, %xmm47
    movapd %xmm47, %xmm52

    # component 3 (vz)
    movapd %xmm15, %xmm47
    mulsd %xmm44, %xmm47
    movapd %xmm25, %xmm48
    mulsd %xmm45, %xmm48
    addsd %xmm48, %xmm47
    movapd %xmm42, %xmm48
    mulsd %xmm46, %xmm48
    addsd %xmm48, %xmm47
    divsd %xmm50, %xmm47
    movapd %xmm47, %xmm53

    # component 4 (e)
    movapd %xmm16, %xmm47
    mulsd %xmm44, %xmm47
    movapd %xmm26, %xmm48
    mulsd %xmm45, %xmm48
    addsd %xmm48, %xmm47
    movapd %xmm43, %xmm48
    mulsd %xmm46, %xmm48
    addsd %xmm48, %xmm47
    divsd %xmm50, %xmm47       # e
    movapd %xmm47, %xmm54

    # clamp e to smalle
    movsd 40(%rsp), %xmm55
    maxsd %xmm54, %xmm55
    movapd %xmm55, %xmm54       # final e

    # 0.5*(vx^2 + vy^2 + vz^2)
    movapd %xmm51, %xmm56
    mulsd %xmm51, %xmm56
    movapd %xmm52, %xmm57
    mulsd %xmm52, %xmm57
    addsd %xmm57, %xmm56
    movapd %xmm53, %xmm57
    mulsd %xmm53, %xmm57
    addsd %xmm57, %xmm56
    mulsd $0.5, %xmm56, %xmm56

    # ei = e - 0.5*...
    movapd %xmm54, %xmm57
    subsd %xmm56, %xmm57

    # clamp ei to smalle
    movsd 40(%rsp), %xmm58
    maxsd %xmm57, %xmm58
    movapd %xmm58, %xmm57

    # store to s
    movsd %xmm50, (%rbx)       # density
    movsd %xmm51, 8(%rbx)      # vx
    movsd %xmm52, 16(%rbx)     # vy
    movsd %xmm53, 24(%rbx)     # vz
    movsd %xmm54, 32(%rbx)     # total energy
    movsd %xmm57, 40(%rbx)     # internal energy

    inc %r8
    jmp .Lloop

.Lend_loop:
    add $64, %rsp
    pop %rbp
    ret
