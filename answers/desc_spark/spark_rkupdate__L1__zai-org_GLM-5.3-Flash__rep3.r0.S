# spark_rkupdate - x86-64, System V, GNU assembler (AT&T syntax)
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalldens... smalle)
#
# Integer args: rdi = n, rsi = s0, rdx = s, rcx = flux
# FP args:      xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#               xmm5 = smalldens, stack[0] = smalle
#
# Uses only SSE2 (128-bit) scalar double instructions.

    .text
    .globl  spark_rkupdate
    .type   spark_rkupdate, @function
spark_rkupdate:
    push    %rbp
    mov     %rsp, %rbp
    sub     $128, %rsp                  # scratch: W[0..4] at 80(%rsp)..112(%rsp)

    # ---- dedicated constant registers ----
    movapd  %xmm2, %xmm8                # xmm8  = c1
    movapd  %xmm3, %xmm9                # xmm9  = c2
    divsd   %xmm1, %xmm0                # xmm0  = dt/dx
    mulsd   %xmm4, %xmm0                # xmm10 = K = c3*dt/dx
    movapd  %xmm0, %xmm10
    movapd  %xmm5, %xmm11               # xmm11 = smalldens
    movsd   16(%rbp), %xmm12            # xmm12 = smalle (first stack argument)
    movabsq $0x3FE0000000000000, %rax   # bit pattern of 0.5
    movq    %rax, %xmm13                # xmm13 = 0.5

.Lcell_loop:
    # rho0 = s0[0], rho = s[0]  (used to form momentum/energy conserved vars)
    movsd   (%rsi), %xmm14              # xmm14 = rho0
    movsd   (%rdx), %xmm15              # xmm15 = rho

    # ---------------- W[0] (mass) ----------------
    # W0 = c1*rho0 + c2*rho - K*(F1m - F0m)
    movsd   (%rsi), %xmm0               # rho0  = U0[0]
    mulsd   %xmm8, %xmm0                # c1*U0[0]
    movsd   (%rdx), %xmm1               # rho   = Us[0]
    mulsd   %xmm9, %xmm1                # c2*Us[0]
    addsd   %xmm1, %xmm0
    movsd   40(%rcx), %xmm1             # F1[0] (right face, mass)
    subsd   (%rcx), %xmm1               # F1[0] - F0[0]
    mulsd   %xmm10, %xmm1               # K*(F1[0]-F0[0])
    subsd   %xmm1, %xmm0                # W[0]
    movsd   %xmm0, 80(%rsp)

    # ---------------- W[1] (x-momentum) ----------------
    # W1 = c1*rho0*vx0 + c2*rho*vx - K*(F1x - F0x)
    movsd   8(%rsi), %xmm0              # vx0
    mulsd   %xmm14, %xmm0               # rho0*vx0 = U0[1]
    mulsd   %xmm8, %xmm0
    movsd   8(%rdx), %xmm1              # vx
    mulsd   %xmm15, %xmm1               # rho*vx = Us[1]
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    movsd   48(%rcx), %xmm1             # F1[1]
    subsd   8(%rcx), %xmm1              # F1[1] - F0[1]
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0                # W[1]
    movsd   %xmm0, 88(%rsp)

    # ---------------- W[2] (y-momentum) ----------------
    movsd   16(%rsi), %xmm0             # vy0
    mulsd   %xmm14, %xmm0               # U0[2]
    mulsd   %xmm8, %xmm0
    movsd   16(%rdx), %xmm1             # vy
    mulsd   %xmm15, %xmm1               # Us[2]
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    movsd   56(%rcx), %xmm1             # F1[2]
    subsd   16(%rcx), %xmm1             # F1[2] - F0[2]
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0                # W[2]
    movsd   %xmm0, 96(%rsp)

    # ---------------- W[3] (z-momentum) ----------------
    movsd   24(%rsi), %xmm0             # vz0
    mulsd   %xmm14, %xmm0               # U0[3]
    mulsd   %xmm8, %xmm0
    movsd   24(%rdx), %xmm1             # vz
    mulsd   %xmm15, %xmm1               # Us[3]
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    movsd   64(%rcx), %xmm1             # F1[3]
    subsd   24(%rcx), %xmm1             # F1[3] - F0[3]
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0                # W[3]
    movsd   %xmm0, 104(%rsp)

    # ---------------- W[4] (energy) ----------------
    movsd   32(%rsi), %xmm0             # E0
    mulsd   %xmm14, %xmm0               # rho0*E0 = U0[4]
    mulsd   %xmm8, %xmm0
    movsd   32(%rdx), %xmm1             # E
    mulsd   %xmm15, %xmm1               # rho*E = Us[4]
    mulsd   %xmm9, %xmm1
    addsd   %xmm1, %xmm0
    movsd   72(%rcx), %xmm1             # F1[4]
    subsd   32(%rcx), %xmm1             # F1[4] - F0[4]
    mulsd   %xmm10, %xmm1
    subsd   %xmm1, %xmm0                # W[4]
    movsd   %xmm0, 112(%rsp)

    # ---------------- primitive update ----------------
    movsd   80(%rsp), %xmm0             # W[0]
    maxsd   %xmm11, %xmm0               # xmm0 = rho' = max(W[0], smalldens)

    movsd   88(%rsp), %xmm1             # W[1]
    divsd   %xmm0, %xmm1                # xmm1 = vx'
    movsd   96(%rsp), %xmm2             # W[2]
    divsd   %xmm0, %xmm2                # xmm2 = vy'
    movsd   104(%rsp), %xmm3            # W[3]
    divsd   %xmm0, %xmm3                # xmm3 = vz'

    movsd   112(%rsp), %xmm4            # W[4]
    divsd   %xmm0, %xmm4                # W[4]/rho'
    maxsd   %xmm12, %xmm4               # xmm4 = E' = max(W[4]/rho', smalle)

    # e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
    movapd  %xmm1, %xmm5
    mulsd   %xmm1, %xmm5                # vx'^2
    movapd  %xmm2, %xmm6
    mulsd   %xmm2, %xmm6                # vy'^2
    addsd   %xmm6, %xmm5
    movapd  %xmm3, %xmm6
    mulsd   %xmm3, %xmm6                # vz'^2
    addsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5               # 0.5*(sum of squares)
    movapd  %xmm4, %xmm7
    subsd   %xmm5, %xmm7                # E' - 0.5*(...)
    maxsd   %xmm12, %xmm7               # xmm7 = e'

    # ---------------- store cell ----------------
    movsd   %xmm0, (%rdx)               # density
    movsd   %xmm1, 8(%rdx)              # x-velocity
    movsd   %xmm2, 16(%rdx)             # y-velocity
    movsd   %xmm3, 24(%rdx)             # z-velocity
    movsd   %xmm4, 32(%rdx)             # total energy per mass
    movsd   %xmm7, 40(%rdx)             # internal energy per mass

    # advance pointers: cell stride 6 doubles (48 bytes), face stride 5 doubles (40 bytes)
    add     $48, %rsi
    add     $48, %rdx
    add     $40, %rcx
    dec     %rdi
    jnz     .Lcell_loop

    mov     %rbp, %rsp
    pop     %rbp
    ret
    .size   spark_rkupdate, .-spark_rkupdate

    .section .note.GNU-stack,"",@progbits
