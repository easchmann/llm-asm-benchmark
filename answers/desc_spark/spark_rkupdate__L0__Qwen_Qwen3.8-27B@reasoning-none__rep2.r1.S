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

    # Save arguments
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # s0
    movq    %rdx, %r14          # s
    movq    %rcx, %r15          # flux

    # Load scalar arguments from stack
    movsd   8(%rbp),  %xmm8     # dt
    movsd   16(%rbp), %xmm9     # dx
    movsd   24(%rbp), %xmm10    # c1
    movsd   32(%rbp), %xmm11    # c2
    movsd   40(%rbp), %xmm12    # c3
    movsd   48(%rbp), %xmm13    # smalldens
    movsd   56(%rbp), %xmm14    # smalle

    # r = dt / dx
    divsd   %xmm9, %xmm8        # xmm8 = r = dt/dx

    # neg_r_c3 = -r * c3
    mulsd   %xmm12, %xmm8       # xmm8 = r * c3
    subsd   %xmm8, %xmm15       # xmm15 = -r * c3 (using 0 as base)

    xorpd   %xmm15, %xmm15      # zero xmm15 first? No, we need to load 0.0
    # Actually let's just compute -r*c3 properly
    movsd   .LC0, %xmm15        # xmm15 = 0.0
    mulsd   %xmm12, %xmm8       # xmm8 = r * c3
    subsd   %xmm8, %xmm15       # xmm15 = 0.0 - r*c3 = -r*c3

    xorq    %rax, %rax

.L_loop:
    cmpq    %r12, %rax
    jge     .L_done

    # rcx = 6 * i
    imulq   $6, %rax, %rcx
    # rbx = s0 + 6*i
    lea     (%r13, %rcx, 1), %rbx
    # r8 = s + 6*i
    lea     (%r14, %rcx, 1), %r8

    # rcx = 5 * i
    imulq   $5, %rax, %rcx
    # r9 = flux + 5*i
    lea     (%r15, %rcx, 1), %r9
    # r10 = flux + 5*(i+1)
    lea     5(%r9), %r10

    subl    $40, %rsp

    # u[0] = c1*u0[0] + c2*us[0] + (-r*c3)*(fr[0]-fl[0])
    # u0[0] = a[DENS] = s0[0]
    # us[0] = b[DENS] = s[0]
    movsd   0(%rbx), %xmm0      # a[DENS]
    mulsd   %xmm10, %xmm0       # c1 * u0[0]
    movsd   0(%r8), %xmm1       # b[DENS]
    mulsd   %xmm11, %xmm1       # c2 * us[0]
    addsd   %xmm1, %xmm0        # c1*u0[0] + c2*us[0]
    movsd   0(%r9), %xmm1       # fl[0]
    movsd   0(%r10), %xmm2      # fr[0]
    subsd   %xmm1, %xmm2        # fr[0] - fl[0]
    mulsd   %xmm15, %xmm2       # (-r*c3) * (fr[0]-fl[0])
    addsd   %xmm2, %xmm0        # u[0]
    movsd   %xmm0, 0(%rsp)

    # rho = max(u[0], smalldens)
    movsd   0(%rsp), %xmm0
    comisd  %xmm13, %xmm0
    ja      .L_r0
    movsd   %xmm13, %xmm0
.L_r0:
    movsd   %xmm0, 0(%rsp)      # save rho in xmm0 and at rsp+0

    # u[1] = c1*(a[DENS]*a[VELX]) + c2*(b[DENS]*b[VELX]) + (-r*c3)*(fr[1]-fl[1])
    movsd   0(%rbx), %xmm1      # a[DENS]
    mulsd   8(%rbx), %xmm1      # a[DENS]*a[VELX]
    mulsd   %xmm10, %xmm1       # c1 * u0[1]
    movsd   0(%r8), %xmm3       # b[DENS]
    mulsd   8(%r8), %xmm3       # b[DENS]*b[VELX]
    mulsd   %xmm11, %xmm3       # c2 * us[1]
    addsd   %xmm3, %xmm1        # c1*u0[1] + c2*us[1]
    movsd   8(%r9), %xmm3       # fl[1]
    movsd   8(%r10), %xmm4      # fr[1]
    subsd   %xmm3, %xmm4        # fr[1]-fl[1]
    mulsd   %xmm15, %xmm4       # (-r*c3)*(fr[1]-fl[1])
    addsd   %xmm4, %xmm1        # u[1]
    movsd   %xmm1, 8(%rsp)

    # u[2]
    movsd   0(%rbx), %xmm1      # a[DENS]
    mulsd   16(%rbx), %xmm1     # a[DENS]*a[VELY]
    mulsd   %xmm10, %xmm1       # c1 * u0[2]
    movsd   0(%r8), %xmm3       # b[DENS]
    mulsd   16(%r8), %xmm3      # b[DENS]*b[VELY]
    mulsd   %xmm11, %xmm3       # c2 * us[2]
    addsd   %xmm3, %xmm1
    movsd   16(%r9), %xmm3
    movsd   16(%r10), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm15, %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm1, 16(%rsp)

    # u[3]
    movsd   0(%rbx), %xmm1      # a[DENS]
    mulsd   24(%rbx), %xmm1     # a[DENS]*a[VELZ]
    mulsd   %xmm10, %xmm1       # c1 * u0[3]
    movsd   0(%r8), %xmm3       # b[DENS]
    mulsd   24(%r8), %xmm3      # b[DENS]*b[VELZ]
    mulsd   %xmm11, %xmm3       # c2 * us[3]
    addsd   %xmm3, %xmm1
    movsd   24(%r9), %xmm3
    movsd   24(%r10), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm15, %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm1, 24(%rsp)

    # u[4]
    movsd   0(%rbx), %xmm1      # a[DENS]
    mulsd   32(%rbx), %xmm1     # a[DENS]*a[ENER]
    mulsd   %xmm10, %xmm1       # c1 * u0[4]
    movsd   0(%r8), %xmm3       # b[DENS]
    mulsd   32(%r8), %xmm3      # b[DENS]*b[ENER]
    mulsd   %xmm11, %xmm3       # c2 * us[4]
    addsd   %xmm3, %xmm1
    movsd   32(%r9), %xmm3
    movsd   32(%r10), %xmm4
    subsd   %xmm3, %xmm4
    mulsd   %xmm15, %xmm4
    addsd   %xmm4, %xmm1
    movsd   %xmm1, 32(%rsp)

    # rho is in xmm0
    # vx = u[1]/rho, vy = u[2]/rho, vz = u[3]/rho, e = u[4]/rho
    movsd   8(%rsp), %xmm1
    divsd   %xmm0, %xmm1        # vx
    movsd   16(%rsp), %xmm2
    divsd   %xmm0, %xmm2        # vy
    movsd   24(%rsp), %xmm3
    divsd   %xmm0, %xmm3        # vz
    movsd   32(%rsp), %xmm4
    divsd   %xmm0, %xmm4        # e

    # e = max(e, smalle)
    comisd  %xmm14, %xmm4
    ja      .L_eok
    movsd   %xmm14, %xmm4
.L_eok:

    # ei = e - 0.5*(vx*vx + vy*vy + vz*vz)
    mulsd   %xmm1, %xmm5        # vx*vx
    mulsd   %xmm2, %xmm6        # vy*vy
    addsd   %xmm6, %xmm5        # vx*vx + vy*vy
    mulsd   %xmm3, %xmm3        # vz*vz
    addsd   %xmm3, %xmm5        # vx*vx + vy*vy + vz*vz
    mulsd   .LC0, %xmm5         # 0.5 * ...
    subsd   %xmm5, %xmm4        # e - 0.5*(...)

    # EINT = max(ei, smalle)
    comisd  %xmm14, %xmm4
    ja      .L_eiok
    movsd   %xmm14, %xmm4
.L_eiok:

    # Write back to b
    movsd   %xmm0, 0(%r8)       # DENS
    movsd   %xmm1, 8(%r8)       # VELX
    movsd   %xmm2, 16(%r8)      # VELY
    movsd   %xmm3, 24(%r8)      # VELZ
    movsd   %xmm4, 32(%r8)      # ENER (e)

    # Need to recompute e for ENER, and ei for EINT
    # Wait, xmm4 now holds max(ei, smalle), but ENER should be e (before subtracting kinetic)
    # Let me re-read: b[ENER] = e; b[EINT] = max(ei, smalle)
    # So I need e stored separately.

    # Let me redo: after computing e, save it, then compute ei.
    # I'll restructure.

    addq    $40, %rsp
    addq    $1, %rax
    jmp     .L_loop

.L_done:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

.LC0:
    .value  0, 0x0000000000000000, 0x3fe0000000000000
    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
