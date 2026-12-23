# x86-64 Linux, AT&T syntax, System V calling convention
#
# void spark_rkupdate(long n, const double *s0, double *s,
#                     const double *flux, double dt, double dx,
#                     double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Args:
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

    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $408, %rsp       # 408 bytes of local space

    # Save integer args to callee-saved registers
    movq    %rdi, %r12       # r12 = n
    movq    %rsi, %r13       # r13 = s0
    movq    %rdx, %r14       # r14 = s
    movq    %rcx, %r15       # r15 = flux

    # Save float args to local stack variables
    # Layout (rsp-relative):
    #   0(%rsp)   = smalle
    #   8(%rsp)   = smalldens
    #   16(%rsp)  = c3
    #   24(%rsp)  = c2
    #   32(%rsp)  = c1
    #   40(%rsp)  = dx
    #   48(%rsp)  = dt
    #   56(%rsp)  = theta (computed)
    #   64(%rsp)  = rho0
    #   72(%rsp)  = U0[0]
    #   80(%rsp)  = U0[1]
    #   88(%rsp)  = U0[2]
    #   96(%rsp)  = U0[3]
    #   104(%rsp) = U0[4]
    #   112(%rsp) = rho_s
    #   120(%rsp) = Us[0]
    #   128(%rsp) = Us[1]
    #   136(%rsp) = Us[2]
    #   144(%rsp) = Us[3]
    #   152(%rsp) = Us[4]
    #   160(%rsp) = Fm[0]
    #   168(%rsp) = Fm[1]
    #   176(%rsp) = Fm[2]
    #   184(%rsp) = Fm[3]
    #   192(%rsp) = Fm[4]
    #   200(%rsp) = Fp[0]
    #   208(%rsp) = Fp[1]
    #   216(%rsp) = Fp[2]
    #   224(%rsp) = Fp[3]
    #   232(%rsp) = Fp[4]
    #   240(%rsp) = DF[0]
    #   248(%rsp) = DF[1]
    #   256(%rsp) = DF[2]
    #   264(%rsp) = DF[3]
    #   272(%rsp) = DF[4]
    #   280(%rsp) = U[0] (rho_tilde)
    #   288(%rsp) = U[1] (m_tilde_x)
    #   296(%rsp) = U[2] (m_tilde_y)
    #   304(%rsp) = U[3] (m_tilde_z)
    #   312(%rsp) = U[4] (E_tilde)
    #   320(%rsp) = rho_plus
    #   328(%rsp) = u_plus_x
    #   336(%rsp) = u_plus_y
    #   344(%rsp) = u_plus_z
    #   352(%rsp) = k_plus
    #   360(%rsp) = q_plus
    #   368(%rsp) = e_plus
    #   376(%rsp) = constant 1.0
    #   384(%rsp) = constant 0.5

    movsd   %xmm6, 0(%rsp)       # smalle
    movsd   %xmm5, 8(%rsp)       # smalldens
    movsd   %xmm4, 16(%rsp)      # c3
    movsd   %xmm3, 24(%rsp)      # c2
    movsd   %xmm2, 32(%rsp)      # c1
    movsd   %xmm1, 40(%rsp)      # dx
    movsd   %xmm0, 48(%rsp)      # dt

    # Store constants: 1.0 and 0.5
    movq    $0x3FF0000000000000, %rax  # 1.0 as bit pattern
    movq    %rax, 376(%rsp)
    movq    $0x3FE0000000000000, %rax  # 0.5 as bit pattern
    movq    %rax, 384(%rsp)

    # Compute theta = c3 * dt
    movsd   16(%rsp), %xmm0      # c3
    mulsd   48(%rsp), %xmm0      # c3 * dt
    movsd   %xmm0, 56(%rsp)      # store theta

    # Loop: i from 0 to n-1
    xorl    %ebx, %ebx           # i = 0

    .Lloop:
    cmpq    %r12, %rbx
    jge     .Ldone

    # Compute offsets
    movq    %rbx, %rax
    imulq   $48, %rax            # rax = 48*i
    leaq    (%r13,%rax), %rcx    # rcx = &s0[6*i]
    leaq    (%r14,%rax), %rdx    # rdx = &s[6*i]

    movq    %rbx, %rax
    imulq   $40, %rax            # rax = 40*i
    leaq    (%r15,%rax), %rsi    # rsi = &flux[5*i]
    leaq    40(%r15,%rax), %r11  # r11 = &flux[5*(i+1)]

    # Load s0 values: rho0, vx0, vy0, vz0, q0
    movsd   0(%rcx), %xmm0       # rho0
    movsd   8(%rcx), %xmm1       # vx0
    movsd   16(%rcx), %xmm2      # vy0
    movsd   24(%rcx), %xmm3      # vz0
    movsd   32(%rcx), %xmm4      # q0

    # Save rho0 for later
    movsd   %xmm0, 64(%rsp)      # rho0

    # U0[0] = rho0
    movsd   %xmm0, 72(%rsp)      # U0[0]

    # U0[1] = rho0 * vx0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 80(%rsp)      # U0[1]

    # U0[2] = rho0 * vy0
    movsd   64(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, 88(%rsp)      # U0[2]

    # U0[3] = rho0 * vz0
    movsd   64(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 96(%rsp)      # U0[3]

    # U0[4] = rho0 * q0
    movsd   64(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, 104(%rsp)     # U0[4]

    # Load s values: rho_s, vx_s, vy_s, vz_s, q_s
    movsd   0(%rdx), %xmm0       # rho_s
    movsd   8(%rdx), %xmm1       # vx_s
    movsd   16(%rdx), %xmm2      # vy_s
    movsd   24(%rdx), %xmm3      # vz_s
    movsd   32(%rdx), %xmm4      # q_s

    # Save rho_s
    movsd   %xmm0, 112(%rsp)     # rho_s

    # Us[0] = rho_s
    movsd   %xmm0, 120(%rsp)     # Us[0]

    # Us[1] = rho_s * vx_s
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, 128(%rsp)     # Us[1]

    # Us[2] = rho_s * vy_s
    movsd   112(%rsp), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   %xmm0, 136(%rsp)     # Us[2]

    # Us[3] = rho_s * vz_s
    movsd   112(%rsp), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, 144(%rsp)     # Us[3]

    # Us[4] = rho_s * q_s
    movsd   112(%rsp), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, 152(%rsp)     # Us[4]

    # Load flux values
    # F_minus = flux[5*i .. 5*i+4]
    # F_plus  = flux[5*(i+1) .. 5*(i+1)+4]
    movsd   0(%rsi), %xmm0       # F_minus[0] (mass)
    movsd   8(%rsi), %xmm1       # F_minus[1] (x-mom)
    movsd   16(%rsi), %xmm2      # F_minus[2] (y-mom)
    movsd   24(%rsi), %xmm3      # F_minus[3] (z-mom)
    movsd   32(%rsi), %xmm4      # F_minus[4] (energy)

    # Save F_minus
    movsd   %xmm0, 160(%rsp)     # Fm[0]
    movsd   %xmm1, 168(%rsp)     # Fm[1]
    movsd   %xmm2, 176(%rsp)     # Fm[2]
    movsd   %xmm3, 184(%rsp)     # Fm[3]
    movsd   %xmm4, 192(%rsp)     # Fm[4]

    # F_plus
    movsd   0(%r11), %xmm0       # F_plus[0]
    movsd   8(%r11), %xmm1       # F_plus[1]
    movsd   16(%r11), %xmm2      # F_plus[2]
    movsd   24(%r11), %xmm3      # F_plus[3]
    movsd   32(%r11), %xmm4      # F_plus[4]

    # Save F_plus
    movsd   %xmm0, 200(%rsp)     # Fp[0]
    movsd   %xmm1, 208(%rsp)     # Fp[1]
    movsd   %xmm2, 216(%rsp)     # Fp[2]
    movsd   %xmm3, 224(%rsp)     # Fp[3]
    movsd   %xmm4, 232(%rsp)     # Fp[4]

    # Compute DF_w = (F_plus[w] - F_minus[w]) / dx for w=0..4
    # DF[0]
    movsd   200(%rsp), %xmm0     # Fp[0]
    subsd   160(%rsp), %xmm0     # Fp[0] - Fm[0]
    divsd   40(%rsp), %xmm0      # / dx
    movsd   %xmm0, 240(%rsp)     # DF[0]

    # DF[1]
    movsd   208(%rsp), %xmm0
    subsd   168(%rsp), %xmm0
    divsd   40(%rsp), %xmm0
    movsd   %xmm0, 248(%rsp)     # DF[1]

    # DF[2]
    movsd   216(%rsp), %xmm0
    subsd   176(%rsp), %xmm0
    divsd   40(%rsp), %xmm0
    movsd   %xmm0, 256(%rsp)     # DF[2]

    # DF[3]
    movsd   224(%rsp), %xmm0
    subsd   184(%rsp), %xmm0
    divsd   40(%rsp), %xmm0
    movsd   %xmm0, 264(%rsp)     # DF[3]

    # DF[4]
    movsd   232(%rsp), %xmm0
    subsd   192(%rsp), %xmm0
    divsd   40(%rsp), %xmm0
    movsd   %xmm0, 272(%rsp)     # DF[4]

    # Now compute U = c1 * U0 + c2 * Us - theta * DF
    # For each component w=0..4:
    # U[w] = c1 * U0[w] + c2 * Us[w] - theta * DF[w]

    # U[0]: rho_tilde
    movsd   32(%rsp), %xmm0      # c1
    mulsd   72(%rsp), %xmm0      # c1 * U0[0]
    movsd   24(%rsp), %xmm1      # c2
    mulsd   120(%rsp), %xmm1     # c2 * Us[0]
    addsd   %xmm1, %xmm0         # c1*U0[0] + c2*Us[0]
    movsd   56(%rsp), %xmm1      # theta
    mulsd   240(%rsp), %xmm1     # theta * DF[0]
    subsd   %xmm1, %xmm0         # result
    movsd   %xmm0, 280(%rsp)     # U[0] = rho_tilde

    # U[1]: m_tilde_x
    movsd   32(%rsp), %xmm0
    mulsd   80(%rsp), %xmm0      # c1 * U0[1]
    movsd   24(%rsp), %xmm1
    mulsd   128(%rsp), %xmm1     # c2 * Us[1]
    addsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   248(%rsp), %xmm1     # theta * DF[1]
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 288(%rsp)     # U[1] = m_tilde_x

    # U[2]: m_tilde_y
    movsd   32(%rsp), %xmm0
    mulsd   88(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   136(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   256(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 296(%rsp)     # U[2] = m_tilde_y

    # U[3]: m_tilde_z
    movsd   32(%rsp), %xmm0
    mulsd   96(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   144(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   264(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 304(%rsp)     # U[3] = m_tilde_z

    # U[4]: E_tilde
    movsd   32(%rsp), %xmm0
    mulsd   104(%rsp), %xmm0
    movsd   24(%rsp), %xmm1
    mulsd   152(%rsp), %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rsp), %xmm1
    mulsd   272(%rsp), %xmm1
    subsd   %xmm1, %xmm0
    movsd   %xmm0, 312(%rsp)     # U[4] = E_tilde

    # Now post-processing:
    # rho_plus = max(rho_tilde, smalldens)
    movsd   280(%rsp), %xmm0     # rho_tilde
    maxsd   8(%rsp), %xmm0       # max(rho_tilde, smalldens)
    movsd   %xmm0, 320(%rsp)     # rho_plus

    # u_plus_x = m_tilde_x / rho_plus
    movsd   288(%rsp), %xmm0     # m_tilde_x
    divsd   320(%rsp), %xmm0     # / rho_plus
    movsd   %xmm0, 328(%rsp)     # u_plus_x

    # u_plus_y
    movsd   296(%rsp), %xmm0
    divsd   320(%rsp), %xmm0
    movsd   %xmm0, 336(%rsp)     # u_plus_y

    # u_plus_z
    movsd   304(%rsp), %xmm0
    divsd   320(%rsp), %xmm0
    movsd   %xmm0, 344(%rsp)     # u_plus_z

    # k_plus = 0.5 * (u_plus_x^2 + u_plus_y^2 + u_plus_z^2)
    movsd   328(%rsp), %xmm0
    mulsd   328(%rsp), %xmm0     # u_plus_x^2
    movsd   336(%rsp), %xmm1
    mulsd   336(%rsp), %xmm1     # u_plus_y^2
    addsd   %xmm1, %xmm0
    movsd   344(%rsp), %xmm1
    mulsd   344(%rsp), %xmm1     # u_plus_z^2
    addsd   %xmm1, %xmm0
    # Multiply by 0.5
    mulsd   384(%rsp), %xmm0
    movsd   %xmm0, 352(%rsp)     # k_plus

    # q_plus = max(smalle, E_tilde / rho_plus)
    movsd   312(%rsp), %xmm0     # E_tilde
    divsd   320(%rsp), %xmm0     # / rho_plus
    maxsd   0(%rsp), %xmm0       # max(smalle, ...)
    movsd   %xmm0, 360(%rsp)     # q_plus

    # e_plus = max(smalle, q_plus - k_plus)
    movsd   360(%rsp), %xmm0     # q_plus
    subsd   352(%rsp), %xmm0     # - k_plus
    maxsd   0(%rsp), %xmm0       # max(smalle, ...)
    movsd   %xmm0, 368(%rsp)     # e_plus

    # Store results to s[i]
    movsd   320(%rsp), 0(%rdx)   # rho_plus
    movsd   328(%rsp), 8(%rdx)   # u_plus_x
    movsd   336(%rsp), 16(%rdx)  # u_plus_y
    movsd   344(%rsp), 24(%rdx)  # u_plus_z
    movsd   360(%rsp), 32(%rdx)  # q_plus
    movsd   368(%rsp), 40(%rdx)  # e_plus

    # Increment i
    addq    $1, %rbx
    jmp     .Lloop

    .Ldone:
    # Epilogue
    addq    $408, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_rkupdate, .-spark_rkupdate
