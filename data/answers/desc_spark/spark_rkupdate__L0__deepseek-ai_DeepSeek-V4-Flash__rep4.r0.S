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

    # compute r = dt / dx
    divsd %xmm1, %xmm0          # xmm0 = dt/dx

    # Align and set up for loops
    xor %rax, %rax              # i = 0
    shl $3, %rax                # i * 8 (for double indexing)
    
    # constants: we'll use xmm8 = r, xmm9 = c1, xmm10 = c2, xmm11 = c3
    movapd %xmm0, %xmm8        # r
    movapd %xmm2, %xmm9        # c1
    movapd %xmm3, %xmm10       # c2
    movapd %xmm4, %xmm11       # c3
    movapd %xmm5, %xmm12       # smalldens
    movapd %xmm6, %xmm13       # smalle

    # Loop counter
    xor %r8, %r8               # i = 0

.Lloop:
    cmp %rdi, %r8
    jge .Lend_loop

    # compute pointers:
    # a = s0 + 6*i, fl = flux + 5*i, fr = flux + 5*(i+1), b = s + 6*i
    mov %r8, %r9
    imul $6, %r9, %r9
    lea (%rsi,%r9,8), %rax     # a
    lea (%rdx,%r9,8), %rbx     # b

    mov %r8, %r10
    imul $5, %r10, %r10
    lea (%rcx,%r10,8), %r11    # fl
    lea 8(%r11), %r12          # fr = fl + 5 doubles (5*8=40, so +8*5)

    # Load u0[0..4] into ymm0 (and ymm1 for extra)
    # density
    movsd (%rax), %xmm14
    # velocities and energy from s0
    movsd 8(%rax), %xmm15
    movsd 16(%rax), %xmm16
    movsd 24(%rax), %xmm17
    movsd 32(%rax), %xmm18
    movsd 40(%rax), %xmm19

    # compute u0:
    # u0[0] = a[DENS]
    # u0[1] = a[DENS]*a[VELX]
    # u0[2] = a[DENS]*a[VELY]
    # u0[3] = a[DENS]*a[VELZ]
    # u0[4] = a[DENS]*a[ENER]
    mulsd %xmm15, %xmm14       # xmm14 = dens*vx
    movapd %xmm14, %xmm20      # save u0[1] later
    movsd (%rax), %xmm14
    mulsd %xmm16, %xmm14
    movapd %xmm14, %xmm21      # u0[2]
    movsd (%rax), %xmm14
    mulsd %xmm17, %xmm14
    movapd %xmm14, %xmm22      # u0[3]
    movsd (%rax), %xmm14
    mulsd %xmm18, %xmm14
    movapd %xmm14, %xmm23      # u0[4]

    movsd (%rax), %xmm14       # u0[0] = density

    # us from b (current s)
    movsd (%rbx), %xmm24       # b[DENS]
    movsd 8(%rbx), %xmm25
    movsd 16(%rbx), %xmm26
    movsd 24(%rbx), %xmm27
    movsd 32(%rbx), %xmm28

    # compute us:
    movapd %xmm24, %xmm29
    mulsd %xmm25, %xmm29       # us[1]
    movapd %xmm24, %xmm30
    mulsd %xmm26, %xmm30       # us[2]
    movapd %xmm24, %xmm31
    mulsd %xmm27, %xmm31       # us[3]
    movapd %xmm24, %xmm32
    mulsd %xmm28, %xmm32       # us[4]
    # us[0] = b[DENS] stays in xmm24

    # Load fl and fr values into xmm33..37 and 38..42
    movsd 0(%r11), %xmm33      # fl[0]
    movsd 8(%r11), %xmm34
    movsd 16(%r11), %xmm35
    movsd 24(%r11), %xmm36
    movsd 32(%r11), %xmm37

    movsd 0(%r12), %xmm38      # fr[0]
    movsd 8(%r12), %xmm39
    movsd 16(%r12), %xmm40
    movsd 24(%r12), %xmm41
    movsd 32(%r12), %xmm42

    # compute -r*(fr-fl) for each component
    subsd %xmm33, %xmm38
    mulsd %xmm8, %xmm38
    xorpd %xmm43, %xmm43
    subsd %xmm38, %xmm43       # negate

    movapd %xmm43, %xmm50      # save negated for component 0

    # component 1
    movapd %xmm34, %xmm38
    subsd %xmm34, %xmm38       # fl[1] - actually we need fr-fl, so:
    movapd %xmm39, %xmm44
    subsd %xmm34, %xmm44       # fr[1] - fl[1]
    mulsd %xmm8, %xmm44
    xorpd %xmm45, %xmm45
    subsd %xmm44, %xmm45
    movapd %xmm45, %xmm51

    # component 2
    movapd %xmm40, %xmm44
    subsd %xmm35, %xmm44
    mulsd %xmm8, %xmm44
    xorpd %xmm45, %xmm45
    subsd %xmm44, %xmm45
    movapd %xmm45, %xmm52

    # component 3
    movapd %xmm41, %xmm44
    subsd %xmm36, %xmm44
    mulsd %xmm8, %xmm44
    xorpd %xmm45, %xmm45
    subsd %xmm44, %xmm45
    movapd %xmm45, %xmm53

    # component 4
    movapd %xmm42, %xmm44
    subsd %xmm37, %xmm44
    mulsd %xmm8, %xmm44
    xorpd %xmm45, %xmm45
    subsd %xmm44, %xmm45
    movapd %xmm45, %xmm54

    # Now compute u[v] = c1*u0[v] + c2*us[v] + c3*xmm5x[v]
    # component 0:
    movapd %xmm14, %xmm55      # u0[0]
    mulsd %xmm9, %xmm55
    movapd %xmm24, %xmm56
    mulsd %xmm10, %xmm56
    addsd %xmm56, %xmm55
    movapd %xmm50, %xmm56
    mulsd %xmm11, %xmm56
    addsd %xmm56, %xmm55       # u[0] = rho_orig

    # rho = max(u[0], smalldens)
    movapd %xmm12, %xmm57
    maxsd %xmm55, %xmm57
    movapd %xmm57, %xmm60      # rho

    # component 1:
    movapd %xmm20, %xmm55
    mulsd %xmm9, %xmm55
    movapd %xmm29, %xmm56
    mulsd %xmm10, %xmm56
    addsd %xmm56, %xmm55
    movapd %xmm51, %xmm56
    mulsd %xmm11, %xmm56
    addsd %xmm56, %xmm55
    divsd %xmm60, %xmm55      # vx
    movapd %xmm55, %xmm61

    # component 2:
    movapd %xmm21, %xmm55
    mulsd %xmm9, %xmm55
    movapd %xmm30, %xmm56
    mulsd %xmm10, %xmm56
    addsd %xmm56, %xmm55
    movapd %xmm52, %xmm56
    mulsd %xmm11, %xmm56
    addsd %xmm56, %xmm55
    divsd %xmm60, %xmm55      # vy
    movapd %xmm55, %xmm62

    # component 3:
    movapd %xmm22, %xmm55
    mulsd %xmm9, %xmm55
    movapd %xmm31, %xmm56
    mulsd %xmm10, %xmm56
    addsd %xmm56, %xmm55
    movapd %xmm53, %xmm56
    mulsd %xmm11, %xmm56
    addsd %xmm56, %xmm55
    divsd %xmm60, %xmm55      # vz
    movapd %xmm55, %xmm63

    # component 4:
    movapd %xmm23, %xmm55
    mulsd %xmm9, %xmm55
    movapd %xmm32, %xmm56
    mulsd %xmm10, %xmm56
    addsd %xmm56, %xmm55
    movapd %xmm54, %xmm56
    mulsd %xmm11, %xmm56
    addsd %xmm56, %xmm55
    divsd %xmm60, %xmm55      # e
    movapd %xmm55, %xmm64

    # e = max(e, smalle)
    movapd %xmm13, %xmm65
    maxsd %xmm64, %xmm65
    movapd %xmm65, %xmm64      # final e

    # 0.5*(vx^2+vy^2+vz^2)
    movapd %xmm61, %xmm66
    mulsd %xmm61, %xmm66
    movapd %xmm62, %xmm67
    mulsd %xmm62, %xmm67
    addsd %xmm67, %xmm66
    movapd %xmm63, %xmm67
    mulsd %xmm63, %xmm67
    addsd %xmm67, %xmm66
    mulsd $0.5, %xmm66, %xmm68

    # ei = e - 0.5*... = e - xmm68
    movapd %xmm64, %xmm69
    subsd %xmm68, %xmm69
    # ei = max(ei, smalle)
    movapd %xmm13, %xmm70
    maxsd %xmm69, %xmm70
    movapd %xmm70, %xmm69

    # store to b
    movsd %xmm60, (%rbx)       # density
    movsd %xmm61, 8(%rbx)      # vx
    movsd %xmm62, 16(%rbx)     # vy
    movsd %xmm63, 24(%rbx)     # vz
    movsd %xmm64, 32(%rbx)     # energy
    movsd %xmm69, 40(%rbx)     # internal energy

    inc %r8
    jmp .Lloop

.Lend_loop:
    pop %rbp
    ret
