    .file   "spark_rkupdate.S"
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function

spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    pushq   %r11
    pushq   %r10
    pushq   %r8
    pushq   %r9

    # Arguments (System V ABI):
    # Integer/pointer args: rdi=n, rsi=s0, rdx=s, rcx=flux
    # Float args: xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

    # Save integer args to callee-saved
    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # s0
    movq    %rdx, %r13          # s
    movq    %rcx, %r12          # flux

    # Save float args to XMM registers
    # We'll use xmm7-xmm15 for our working values
    movsd   %xmm1, %xmm8        # dx in xmm8
    movsd   %xmm2, %xmm9        # c1 in xmm9
    movsd   %xmm3, %xmm10       # c2 in xmm10
    movsd   %xmm4, %xmm11       # c3 in xmm11
    movsd   %xmm5, %xmm12       # smalldens in xmm12
    movsd   %xmm6, %xmm13       # smalle in xmm13

    # r = dt / dx
    movsd   %xmm0, %xmm14
    divsd   %xmm8, %xmm14       # xmm14 = r = dt/dx

    # cr = c3 * r
    mulsd   %xmm14, %xmm11      # xmm11 = cr = c3 * r

    # Prepare 0.5
    movsd   .LC_half, %xmm15

    xorq    %rax, %rax          # loop counter i = 0

.L_loop:
    cmpq    %r15, %rax
    jge     .L_done

    # Compute offsets using mul (since scale must be 1,2,4,8)
    # 6*i for state arrays:
    # r14 = s0 + 6*i
    # r13 = s + 6*i
    movq    %rax, %rbx
    leaq    (%rbx, %rbx, 2), %rbx   # rbx = 3*i
    leaq    (%rbx, %rbx, 2), %rbx   # rbx = 6*i
    addq    %r14, %rbx              # rbx = s0 + 6*i

    movq    %rax, %r8
    leaq    (%r8, %r8, 2), %r8      # r8 = 3*i
    leaq    (%r8, %r8, 2), %r8      # r8 = 6*i
    addq    %r13, %r8               # r8 = s + 6*i

    # 5*i for flux arrays:
    # flux + 5*i and flux + 5*(i+1)
    movq    %rax, %r9
    leaq    (%r9, %r9, 2), %r9      # r9 = 3*i
    leaq    (%r9, %r9, 4), %r9      # r9 = 3*i + 4*i = 7*i ... wrong
    # Let me redo: 5*i = 4*i + i
    movq    %rax, %r9
    leaq    (%rax, %r9, 4), %r9     # r9 = 5*i
    addq    %r12, %r9               # r9 = flux + 5*i

    # r10 = flux + 5*(i+1) = flux + 5*i + 5
    addq    $5, %r9                 # temp: r9 = flux + 5*i + 5
    # Wait, we need both r9 (left face) and r10 (right face)
    # Let me recompute properly

    # Left face: flux + 5*i
    movq    %rax, %r9
    leaq    (%rax, %r9, 4), %r9     # r9 = 5*i
    addq    %r12, %r9               # r9 = flux + 5*i (left face)

    # Right face: flux + 5*(i+1) = flux + 5*i + 5
    leaq    5(%r9), %r10            # r10 = flux + 5*i + 5 (right face)

    # Load a[DENS] = s0[6*i+0]
    movsd   0(%rbx), %xmm0      # a[DENS]
    # Load b[DENS] = s[6*i+0]
    movsd   0(%r8), %xmm1        # b[DENS]

    # u[0] = c1*a[DENS] + c2*b[DENS] + cr*(fl[0]-fr[0])
    mulsd   %xmm9, %xmm2         # c1 * a[DENS]
    mulsd   %xmm10, %xmm3        # c2 * b[DENS]
    addsd   %xmm3, %xmm2         # c1*u0[0] + c2*us[0]
    movsd   0(%r9), %xmm3        # fl[0]
    movsd   0(%r10), %xmm4       # fr[0]
    subsd   %xmm4, %xmm3         # fl[0] - fr[0]
    mulsd   %xmm11, %xmm3        # cr * (fl[0]-fr[0])
    addsd   %xmm3, %xmm2         # u[0]

    # rho = max(u[0], smalldens)
    movsd   %xmm2, %xmm3
    comisd  %xmm12, %xmm3
    jbe     .L_rho_ok
    movsd   %xmm12, %xmm3
.L_rho_ok:
    # xmm3 = rho

    # u[1] = c1*(a[DENS]*a[VELX]) + c2*(b[DENS]*b[VELX]) + cr*(fl[1]-fr[1])
    mulsd   8(%rbx), %xmm0       # a[DENS]*a[VELX]
    mulsd   %xmm9, %xmm0         # c1 * u0[1]
    mulsd   8(%r8), %xmm1        # b[DENS]*b[VELX]
    mulsd   %xmm10, %xmm1        # c2 * us[1]
    addsd   %xmm1, %xmm0         # c1*u0[1] + c2*us[1]
    movsd   8(%r9), %xmm1        # fl[1]
    movsd   8(%r10), %xmm4       # fr[1]
    subsd   %xmm4, %xmm1         # fl[1]-fr[1]
    mulsd   %xmm11, %xmm1        # cr*(fl[1]-fr[1])
    addsd   %xmm1, %xmm0         # u[1]

    # vx = u[1] / rho
    divsd   %xmm3, %xmm0         # vx in xmm0

    # u[2] = c1*(a[DENS]*a[VELY]) + c2*(b[DENS]*b[VELY]) + cr*(fl[2]-fr[2])
    mulsd   16(%rbx), %xmm1      # a[DENS]*a[VELY]
    mulsd   %xmm9, %xmm1         # c1 * u0[2]
    mulsd   16(%r8), %xmm4       # b[DENS]*b[VELY]
    mulsd   %xmm10, %xmm4        # c2 * us[2]
    addsd   %xmm4, %xmm1         # c1*u0[2] + c2*us[2]
    movsd   16(%r9), %xmm4       # fl[2]
    movsd   16(%r10), %xmm5      # fr[2]
    subsd   %xmm5, %xmm4         # fl[2]-fr[2]
    mulsd   %xmm11, %xmm4        # cr*(fl[2]-fr[2])
    addsd   %xmm4, %xmm1         # u[2]

    # vy = u[2] / rho
    divsd   %xmm3, %xmm1         # vy in xmm1

    # u[3] = c1*(a[DENS]*a[VELZ]) + c2*(b[DENS]*b[VELZ]) + cr*(fl[3]-fr[3])
    mulsd   24(%rbx), %xmm4      # a[DENS]*a[VELZ]
    mulsd   %xmm9, %xmm4         # c1 * u0[3]
    mulsd   24(%r8), %xmm5       # b[DENS]*b[VELZ]
    mulsd   %xmm10, %xmm5        # c2 * us[3]
    addsd   %xmm5, %xmm4         # c1*u0[3] + c2*us[3]
    movsd   24(%r9), %xmm5       # fl[3]
    movsd   24(%r10), %xmm6      # fr[3]
    subsd   %xmm6, %xmm5         # fl[3]-fr[3]
    mulsd   %xmm11, %xmm5        # cr*(fl[3]-fr[3])
    addsd   %xmm5, %xmm4         # u[3]

    # vz = u[3] / rho
    divsd   %xmm3, %xmm4         # vz in xmm4

    # u[4] = c1*(a[DENS]*a[ENER]) + c2*(b[DENS]*b[ENER]) + cr*(fl[4]-fr[4])
    mulsd   32(%rbx), %xmm5      # a[DENS]*a[ENER]
    mulsd   %xmm9, %xmm5         # c1 * u0[4]
    mulsd   32(%r8), %xmm6       # b[DENS]*b[ENER]
    mulsd   %xmm10, %xmm6        # c2 * us[4]
    addsd   %xmm6, %xmm5         # c1*u0[4] + c2*us[4]
    movsd   32(%r9), %xmm6       # fl[4]
    movsd   32(%r10), %xmm7      # fr[4]
    subsd   %xmm7, %xmm6         # fl[4]-fr[4]
    mulsd   %xmm11, %xmm6        # cr*(fl[4]-fr[4])
    addsd   %xmm6, %xmm5         # u[4]

    # e = u[4] / rho
    divsd   %xmm3, %xmm5         # e in xmm5

    # e = max(e, smalle)
    comisd  %xmm13, %xmm5
    jbe     .L_e_ok
    movsd   %xmm13, %xmm5
.L_e_ok:
    # xmm5 = e (final)

    # Save e for later use (b[ENER] = e)
    movsd   %xmm5, %xmm2

    # ei = e - 0.5*(vx*vx + vy*vy + vz*vz)
    # vx in xmm0, vy in xmm1, vz in xmm4
    mulsd   %xmm0, %xmm0         # vx*vx
    mulsd   %xmm1, %xmm1         # vy*vy
    addsd   %xmm1, %xmm0         # vx^2 + vy^2
    mulsd   %xmm4, %xmm4         # vz*vz
    addsd   %xmm4, %xmm0         # vx^2 + vy^2 + vz^2
    mulsd   %xmm15, %xmm0        # 0.5 * (vx^2+vy^2+vz^2)
    subsd   %xmm0, %xmm5         # ei = e - 0.5*(...)

    # EINT = max(ei, smalle)
    comisd  %xmm13, %xmm5
    jbe     .L_ei_ok
    movsd   %xmm13, %xmm5
.L_ei_ok:
    # xmm5 = EINT

    # Write back
    # b[DENS] = rho (xmm3)
    movsd   %xmm3, 0(%r8)
    # b[VELX] = vx (xmm0)
    movsd   %xmm0, 8(%r8)
    # b[VELY] = vy (xmm1)
    movsd   %xmm1, 16(%r8)
    # b[VELZ] = vz (xmm4)
    movsd   %xmm4, 24(%r8)
    # b[ENER] = e (xmm2)
    movsd   %xmm2, 32(%r8)
    # b[EINT] = EINT (xmm5)
    movsd   %xmm5, 40(%r8)

    addq    $1, %rax
    jmp     .L_loop

.L_done:
    popq    %r9
    popq    %r8
    popq    %r10
    popq    %r11
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .rodata
    .align 8
.LC_half:
    .value 1152921504606846976  # 0.5 in double

    .size spark_rkupdate, .-spark_rkupdate
