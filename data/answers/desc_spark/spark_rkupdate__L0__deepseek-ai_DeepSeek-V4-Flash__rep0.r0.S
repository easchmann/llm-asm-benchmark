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

    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # r = dt / dx
    divsd  %xmm1, %xmm0
    movsd  %xmm0, %xmm14           # xmm14 = r

    # Load constants
    movsd  %xmm5, %xmm12           # smalldens
    movsd  %xmm6, %xmm13           # smalle

    # Zero loop counter
    xor    %rax, %rax

    # Precompute c1, c2, c3 into registers
    movapd %xmm2, %xmm15           # c1
    movapd %xmm3, %xmm11           # c2
    movapd %xmm4, %xmm10           # c3

.Lloop:
    cmp    %rdi, %rax
    jge    .Ldone

    # Pointer arithmetic
    imul   $48, %rax, %r8          # 6 doubles * 8 bytes = 48
    lea    (%rsi, %r8), %r9        # a = s0 + 6*i
    lea    (%rdx, %r8), %r10       # b = s + 6*i
    imul   $40, %rax, %rbx         # 5 doubles * 8 bytes = 40
    lea    (%rcx, %rbx), %r11      # fl = flux + 5*i
    lea    40(%r11), %r12          # fr = flux + 5*(i+1)

    # Compute u0 = { a[0], a[0]*a[1], a[0]*a[2], a[0]*a[3], a[0]*a[4] }
    movsd  0(%r9), %xmm0           # a[0]
    movsd  %xmm0, %xmm1
    mulsd  8(%r9), %xmm1           # a[0]*a[1]
    movsd  %xmm0, %xmm2
    mulsd  16(%r9), %xmm2          # a[0]*a[2]
    movsd  %xmm0, %xmm3
    mulsd  24(%r9), %xmm3          # a[0]*a[3]
    movsd  %xmm0, %xmm4
    mulsd  32(%r9), %xmm4          # a[0]*a[4]

    # Store u0 values on stack
    sub    $80, %rsp
    movsd  %xmm0, 0(%rsp)          # u0[0]
    movsd  %xmm1, 8(%rsp)
    movsd  %xmm2, 16(%rsp)
    movsd  %xmm3, 24(%rsp)
    movsd  %xmm4, 32(%rsp)

    # Compute us = { b[0], b[0]*b[1], b[0]*b[2], b[0]*b[3], b[0]*b[4] }
    movsd  0(%r10), %xmm0          # b[0]
    movsd  %xmm0, %xmm1
    mulsd  8(%r10), %xmm1          # b[0]*b[1]
    movsd  %xmm0, %xmm2
    mulsd  16(%r10), %xmm2         # b[0]*b[2]
    movsd  %xmm0, %xmm3
    mulsd  24(%r10), %xmm3         # b[0]*b[3]
    movsd  %xmm0, %xmm4
    mulsd  32(%r10), %xmm4         # b[0]*b[4]

    # Store us values on stack
    movsd  %xmm0, 40(%rsp)         # us[0]
    movsd  %xmm1, 48(%rsp)
    movsd  %xmm2, 56(%rsp)
    movsd  %xmm3, 64(%rsp)
    movsd  %xmm4, 72(%rsp)

    # For each v in [0..5)
    xor    %r13, %r13              # v counter
.Lvloop:
    cmp    $5, %r13
    jge    .Lvloop_done

    # delta = r * (fr[v] - fl[v])
    movsd  (%r12,%r13,8), %xmm7    # fr[v]
    movsd  (%r11,%r13,8), %xmm8    # fl[v]
    subsd  %xmm8, %xmm7            # fr[v] - fl[v]
    mulsd  %xmm14, %xmm7           # r * (fr[v] - fl[v])

    # u[v] = c1*u0[v] + c2*us[v] + c3*(-delta)
    movsd  (%rsp,%r13,8), %xmm0    # u0[v]
    mulsd  %xmm15, %xmm0           # c1*u0[v]
    movsd  40(%rsp,%r13,8), %xmm1  # us[v]
    mulsd  %xmm11, %xmm1           # c2*us[v]
    addsd  %xmm1, %xmm0            # c1*u0 + c2*us
    xorps  %xmm9, %xmm9
    subsd  %xmm7, %xmm9           # -delta
    mulsd  %xmm10, %xmm9           # c3*(-delta)
    addsd  %xmm0, %xmm9           # final u[v]

    # Store u[v] on stack
    movsd  %xmm9, 80(%rsp)

    inc    %r13
    jmp    .Lvloop
.Lvloop_done:

    # Now process the computed u[0..4]
    movsd  80(%rsp), %xmm0         # u[0] = rho candidate
    comisd %xmm12, %xmm0           # compare to smalldens
    jbe   .Luse_smalldens
    movsd  %xmm0, %xmm1            # rho = u[0]
    jmp   .Lrho_done
.Luse_smalldens:
    movsd  %xmm12, %xmm1           # rho = smalldens
.Lrho_done:

    # rho is now in xmm1
    # Compute vx = u[1] / rho
    movsd  88(%rsp), %xmm0         # u[1]
    divsd  %xmm1, %xmm0            # vx
    movsd  %xmm0, 96(%rsp)         # store vx

    # vy = u[2] / rho
    movsd  96(%rsp), %xmm0         # (must load u[2] from 96? wait adjust)
    # Actually u[1] is at 88, u[2] at 96, u[3] at 104, u[4] at 112
    movsd  96(%rsp), %xmm0         # u[2]
    divsd  %xmm1, %xmm0            # vy
    movsd  %xmm0, 104(%rsp)        # store vy

    # vz = u[3] / rho
    movsd  104(%rsp), %xmm0        # u[3] (careful: we used 104 for vy? no)
    # fix: need to reassign:
    movsd  96(%rsp), %xmm0         # u[2]
    divsd  %xmm1, %xmm0            # vy
    movsd  %xmm0, 104(%rsp)        # store vy

    movsd  104(%rsp), %xmm0        # load u[3]
    divsd  %xmm1, %xmm0            # vz
    movsd  %xmm0, 112(%rsp)        # store vz

    # e = u[4] / rho
    movsd  112(%rsp), %xmm0        # u[4]
    divsd  %xmm1, %xmm0            # e
    # e = max(smalle, e)
    comisd %xmm13, %xmm0
    ja    .Luse_e
    movsd  %xmm13, %xmm0
.Luse_e:
    movsd  %xmm0, 120(%rsp)        # store e

    # ei = e - 0.5*(vx^2 + vy^2 + vz^2)
    movsd  96(%rsp), %xmm2         # vx
    mulsd  %xmm2, %xmm2            # vx^2
    movsd  104(%rsp), %xmm3        # vy
    mulsd  %xmm3, %xmm3            # vy^2
    addsd  %xmm3, %xmm2
    movsd  112(%rsp), %xmm3        # vz
    mulsd  %xmm3, %xmm3            # vz^2
    addsd  %xmm2, %xmm3
    mulsd  .Lhalf(%rip), %xmm3    # 0.5 * sum
    movsd  120(%rsp), %xmm0        # e
    subsd  %xmm3, %xmm0            # ei
    # ei = max(smalle, ei)
    comisd %xmm13, %xmm0
    ja    .Luse_ei
    movsd  %xmm13, %xmm0
.Luse_ei:

    # Store results to b[]
    movsd  %xmm1, 0(%r10)          # b[DENS]
    movsd  96(%rsp), %xmm2         # vx
    movsd  %xmm2, 8(%r10)          # b[VELX]
    movsd  104(%rsp), %xmm2        # vy
    movsd  %xmm2, 16(%r10)         # b[VELY]
    movsd  112(%rsp), %xmm2        # vz
    movsd  %xmm2, 24(%r10)         # b[VELZ]
    movsd  120(%rsp), %xmm2        # e
    movsd  %xmm2, 32(%r10)         # b[ENER]
    movsd  %xmm0, 40(%r10)         # b[EINT]

    add    $80, %rsp               # restore stack

    inc    %rax
    jmp    .Lloop

.Ldone:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

.section .rodata
.Lhalf:
    .double 0.5
