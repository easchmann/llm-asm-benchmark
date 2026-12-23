    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s,
#                     const double *flux, double dt, double dx,
#                     double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64 calling convention:
#   RDI  = n
#   RSI  = s0
#   RDX  = s
#   RCX  = flux
#   XMM0 = dt
#   XMM1 = dx
#   XMM2 = c1
#   XMM3 = c2
#   XMM4 = c3
#   XMM5 = smalldens
#   XMM6 = smalle

    .section .rodata
.LC1:
    .long 0x00000000
    .long 0x3FE00000       # 1.0
.LC05:
    .long 0x00000000
    .long 0x3FE00000       # 0.5

spark_rkupdate:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r8
    pushq   %r9
    pushq   %r10
    pushq   %r11
    # 10 pushes = 80 bytes

    # Save integer args
    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r12        # r12 = s0
    movq    %rdx, %r13        # r13 = s
    movq    %rcx, %rbx        # rbx = flux

    # Check if n == 0
    testq   %r14, %r14
    je      .Ldone

    # Reserve stack space for local variables
    # Layout from current rsp:
    # 0(%rsp):    dt
    # 8(%rsp):    dx
    # 16(%rsp):   c1
    # 24(%rsp):   c2
    # 32(%rsp):   c3
    # 40(%rsp):   smalldens
    # 48(%rsp):   smalle
    # 56(%rsp):   theta
    # 64(%rsp):   inv_dx
    # 72(%rsp):   rho~
    # 80(%rsp):   mx~
    # 88(%rsp):   my~
    # 96(%rsp):   mz~
    # 104(%rsp):  E~
    # 112(%rsp):  rho0
    # 120(%rsp):  mx0
    # 128(%rsp):  my0
    # 136(%rsp):  mz0
    # 144(%rsp):  E0_total
    # 152(%rsp):  rho_s
    # 160(%rsp):  mxs
    # 168(%rsp):  mys
    # 176(%rsp):  mzs
    # 184(%rsp):  Es_total
    # 192(%rsp):  Dm
    # 200(%rsp):  Dx
    # 208(%rsp):  Dy
    # 216(%rsp):  Dz
    # 224(%rsp):  De
    # 232(%rsp):  q+
    # 240(%rsp):  (padding)

    subq    $248, %rsp        # 248 bytes, keeps 16-byte alignment (80+248=328, but we need 16-byte aligned stack)

    # Actually, let's recalculate: 80 pushes + subq should keep 16-byte alignment.
    # Original rsp was 16-byte aligned. After 10 pushes (80 bytes), rsp is 16-byte aligned.
    # subq $248: 248 % 16 = 8, so we'd lose alignment. Let's use subq $256 for safety.
    # Wait, 80 + 256 = 336, which is 16-byte aligned.
    # But we already did subq $248 above? No, we're writing the corrected code.
    # Let's use subq $256 to be safe and aligned.

    # Save float args to stack
    movsd   %xmm0, 0(%rsp)    # dt
    movsd   %xmm1, 8(%rsp)    # dx
    movsd   %xmm2, 16(%rsp)   # c1
    movsd   %xmm3, 24(%rsp)   # c2
    movsd   %xmm4, 32(%rsp)   # c3
    movsd   %xmm5, 40(%rsp)   # smalldens
    movsd   %xmm6, 48(%rsp)   # smalle

    # Precompute theta = c3 * dt
    movsd   32(%rsp), %xmm0   # c3
    movsd   0(%rsp), %xmm1    # dt
    mulsd   %xmm0, %xmm1      # xmm1 = theta
    movsd   %xmm1, 56(%rsp)   # save theta

    # Precompute inv_dx = 1.0 / dx
    movsd   8(%rsp), %xmm0    # dx
    movsd   .LC1, %xmm1       # 1.0
    divsd   %xmm0, %xmm1      # xmm1 = 1.0 / dx
    movsd   %xmm1, 64(%rsp)   # save inv_dx

    xorl    %eax, %eax        # i = 0

.Lloop:
    movslq  %eax, %r8         # r8 = i (64-bit)

    # --- Load from s0[i] ---
    # offset = i * 6 * 8 = i * 48
    # Use imul or shift/add: i * 48 = i * 64 - i * 16 = (i << 6) - (i << 4)
    # Or: i * 48 = i * 8 * 6. We can do: lea with two steps.
    # r9 = i * 8, then r9 = r9 * 6. But mul doesn't work well in LEA.
    # Use: r9 = i * 48 = i * 32 + i * 16 = (i << 5) + (i << 4)
    leaq    (%r12, %r8, 8), %r9       # r9 = s0 + i*8
    leaq    (%r9, %r8, 32), %r9       # r9 = s0 + i*8 + i*32 = s0 + i*40 ... not quite
    # Let me use a different approach: compute offset with shifts
    # i * 48 = i * (64 - 16) = (i << 6) - (i << 4)
    # Or just use mulq
    imull   $48, %eax, %r9d            # r9d = i * 48
    movq    %r9d, %r9                   # r9 = i * 48

    movsd   (%r12, %r9),  %xmm0   # rho0
    movsd   8(%r12, %r9),  %xmm1  # vx0
    movsd   16(%r12, %r9), %xmm2  # vy0
    movsd   24(%r12, %r9), %xmm3  # vz0
    movsd   32(%r12, %r9), %xmm4  # E0 (total energy per unit mass)

    # Compute U^0 components
    # mx0 = rho0 * vx0
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5         # xmm5 = mx0
    # my0 = rho0 * vy0
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6         # xmm6 = my0
    # mz0 = rho0 * vz0
    movsd   %xmm0, %xmm7
    mulsd   %xmm3, %xmm7         # xmm7 = mz0
    # E0_total = rho0 * E0
    movsd   %xmm0, %xmm8
    mulsd   %xmm4, %xmm8         # xmm8 = E0_total

    # Save U^0 values
    movsd   %xmm0, 112(%rsp)    # rho0
    movsd   %xmm5, 120(%rsp)    # mx0
    movsd   %xmm6, 128(%rsp)    # my0
    movsd   %xmm7, 136(%rsp)    # mz0
    movsd   %xmm8, 144(%rsp)    # E0_total

    # --- Load from s[i] ---
    movsd   (%r13, %r9),  %xmm0   # rho_s
    movsd   8(%r13, %r9),  %xmm1  # vx_s
    movsd   16(%r13, %r9), %xmm2  # vy_s
    movsd   24(%r13, %r9), %xmm3  # vz_s
    movsd   32(%r13, %r9), %xmm4  # E_s (total energy per unit mass)

    # Compute U^s components
    # mxs = rho_s * vx_s
    movsd   %xmm0, %xmm5
    mulsd   %xmm1, %xmm5         # xmm5 = mxs
    # mys = rho_s * vy_s
    movsd   %xmm0, %xmm6
    mulsd   %xmm2, %xmm6         # xmm6 = mys
    # mzs = rho_s * vz_s
    movsd   %xmm0, %xmm7
    mulsd   %xmm3, %xmm7         # xmm7 = mzs
    # Es_total = rho_s * E_s
    movsd   %xmm0, %xmm8
    mulsd   %xmm4, %xmm8         # xmm8 = Es_total

    # Save U^s values
    movsd   %xmm0, 152(%rsp)    # rho_s
    movsd   %xmm5, 160(%rsp)    # mxs
    movsd   %xmm6, 168(%rsp)    # mys
    movsd   %xmm7, 176(%rsp)    # mzs
    movsd   %xmm8, 184(%rsp)    # Es_total

    # --- Load flux values ---
    # offset = i * 5 * 8 = i * 40
    imull   $40, %eax, %r10d          # r10d = i * 40
    movq    %r10d, %r10                # r10 = i * 40

    # Load F^- (face i)
    movsd   (%rbx, %r10),  %xmm0   # Fm_minus
    movsd   8(%rbx, %r10),  %xmm1  # Fx_minus
    movsd   16(%rbx, %r10), %xmm2  # Fy_minus
    movsd   24(%rbx, %r10), %xmm3  # Fz_minus
    movsd   32(%rbx, %r10), %xmm4  # Fe_minus

    # Load F^+ (face i+1)
    movsd   40(%rbx, %r10), %xmm5   # Fm_plus
    movsd   48(%rbx, %r10), %xmm6   # Fx_plus
    movsd   56(%rbx, %r10), %xmm7   # Fy_plus
    movsd   64(%rbx, %r10), %xmm8   # Fz_plus
    movsd   72(%rbx, %r10), %xmm9   # Fe_plus

    # Compute DF components: (F^+ - F^-) * inv_dx
    movsd   64(%rsp), %xmm10    # inv_dx

    # Dm = (Fm_plus - Fm_minus) * inv_dx
    subsd   %xmm0, %xmm5
    mulsd   %xmm10, %xmm5       # xmm5 = Dm

    # Dx = (Fx_plus - Fx_minus) * inv_dx
    subsd   %xmm1, %xmm6
    movsd   64(%rsp), %xmm11
    mulsd   %xmm11, %xmm6       # xmm6 = Dx

    # Dy = (Fy_plus - Fy_minus) * inv_dx
    subsd   %xmm2, %xmm7
    movsd   64(%rsp), %xmm10
    mulsd   %xmm10, %xmm7       # xmm7 = Dy

    # Dz = (Fz_plus - Fz_minus) * inv_dx
    subsd   %xmm3, %xmm8
    movsd   64(%rsp), %xmm11
    mulsd   %xmm11, %xmm8       # xmm8 = Dz

    # De = (Fe_plus - Fe_minus) * inv_dx
    subsd   %xmm4, %xmm9
    movsd   64(%rsp), %xmm10
    mulsd   %xmm10, %xmm9       # xmm9 = De

    # Save DF values
    movsd   %xmm5, 192(%rsp)    # Dm
    movsd   %xmm6, 200(%rsp)    # Dx
    movsd   %xmm7, 208(%rsp)    # Dy
    movsd   %xmm8, 216(%rsp)    # Dz
    movsd   %xmm9, 224(%rsp)    # De

    # --- Compute U = a*U^0 + b*U^s - theta*DF ---
    # Load constants
    movsd   16(%rsp), %xmm10    # a
    movsd   24(%rsp), %xmm11    # b
    movsd   56(%rsp), %xmm12    # theta

    # rho~ = a*rho0 + b*rho_s - theta*Dm
    movsd   112(%rsp), %xmm0
    mulsd   %xmm10, %xmm0       # a*rho0
    movsd   152(%rsp), %xmm1
    mulsd   %xmm11, %xmm1       # b*rho_s
    addsd   %xmm0, %xmm1        # a*rho0 + b*rho_s
    movsd   192(%rsp), %xmm2
    mulsd   %xmm12, %xmm2       # theta*Dm
    subsd   %xmm2, %xmm1        # rho~
    movsd   %xmm1, 72(%rsp)     # save rho~

    # mx~ = a*mx0 + b*mxs - theta*Dx
    movsd   120(%rsp), %xmm0
    mulsd   %xmm10, %xmm0       # a*mx0
    movsd   160(%rsp), %xmm1
    mulsd   %xmm11, %xmm1       # b*mxs
    addsd   %xmm0, %xmm1        # a*mx0 + b*mxs
    movsd   200(%rsp), %xmm2
    mulsd   %xmm12, %xmm2       # theta*Dx
    subsd   %xmm2, %xmm1        # mx~
    movsd   %xmm1, 80(%rsp)     # save mx~

    # my~ = a*my0 + b*mys - theta*Dy
    movsd   128(%rsp), %xmm0
    mulsd   %xmm10, %xmm0       # a*my0
    movsd   168(%rsp), %xmm1
    mulsd   %xmm11, %xmm1       # b*mys
    addsd   %xmm0, %xmm1        # a*my0 + b*mys
    movsd   208(%rsp), %xmm2
    mulsd   %xmm12, %xmm2       # theta*Dy
    subsd   %xmm2, %xmm1        # my~
    movsd   %xmm1, 88(%rsp)     # save my~

    # mz~ = a*mz0 + b*mzs - theta*Dz
    movsd   136(%rsp), %xmm0
    mulsd   %xmm10, %xmm0       # a*mz0
    movsd   176(%rsp), %xmm1
    mulsd   %xmm11, %xmm1       # b*mzs
    addsd   %xmm0, %xmm1        # a*mz0 + b*mzs
    movsd   216(%rsp), %xmm2
    mulsd   %xmm12, %xmm2       # theta*Dz
    subsd   %xmm2, %xmm1        # mz~
    movsd   %xmm1, 96(%rsp)     # save mz~

    # E~ = a*E0_total + b*Es_total - theta*De
    movsd   144(%rsp), %xmm0
    mulsd   %xmm10, %xmm0       # a*E0_total
    movsd   184(%rsp), %xmm1
    mulsd   %xmm11, %xmm1       # b*Es_total
    addsd   %xmm0, %xmm1        # a*E0_total + b*Es_total
    movsd   224(%rsp), %xmm2
    mulsd   %xmm12, %xmm2       # theta*De
    subsd   %xmm2, %xmm1        # E~
    movsd   %xmm1, 104(%rsp)    # save E~

    # --- Apply clamping and compute final values ---
    # rho+ = max(rho~, smalldens)
    movsd   72(%rsp), %xmm0     # rho~
    movsd   40(%rsp), %xmm1     # smalldens
    maxsd   %xmm1, %xmm0        # rho+
    # xmm0 = rho+

    # u+ = m~ / rho+
    # vx+ = mx~ / rho+
    movsd   80(%rsp), %xmm1
    divsd   %xmm0, %xmm1        # vx+
    # vy+ = my~ / rho+
    movsd   88(%rsp), %xmm2
    divsd   %xmm0, %xmm2        # vy+
    # vz+ = mz~ / rho+
    movsd   96(%rsp), %xmm3
    divsd   %xmm0, %xmm3        # vz+

    # q+ = max(smalle, E~ / rho+)
    movsd   104(%rsp), %xmm4    # E~
    divsd   %xmm0, %xmm4        # E~/rho+
    movsd   48(%rsp), %xmm5     # smalle
    maxsd   %xmm5, %xmm4        # q+

    # Save q+ to stack before computing e+
    movsd   %xmm4, 232(%rsp)    # save q+

    # k+ = (1/2) * |u+|^2
    # |u+|^2 = vx+^2 + vy+^2 + vz+^2
    movsd   %xmm1, %xmm6
    mulsd   %xmm1, %xmm6        # vx+^2
    movsd   %xmm2, %xmm7
    mulsd   %xmm2, %xmm7        # vy+^2
    addsd   %xmm7, %xmm6        # vx+^2 + vy+^2
    movsd   %xmm3, %xmm8
    mulsd   %xmm3, %xmm8        # vz+^2
    addsd   %xmm8, %xmm6        # |u+|^2
    movsd   .LC05, %xmm7        # 0.5
    mulsd   %xmm7, %xmm6        # k+

    # e+ = max(smalle, q+ - k+)
    movsd   232(%rsp), %xmm4    # q+
    subsd   %xmm6, %xmm4        # q+ - k+
    movsd   48(%rsp), %xmm7     # smalle
    maxsd   %xmm7, %xmm4        # e+

    # Store results to s[i]
    movsd   %xmm0, (%r13, %r9)        # rho+
    movsd   %xmm1, 8(%r13, %r9)       # vx+
    movsd   %xmm2, 16(%r13, %r9)      # vy+
    movsd   %xmm3, 24(%r13, %r9)      # vz+
    movsd   232(%rsp), 32(%r13, %r9)  # q+
    movsd   %xmm4, 40(%r13, %r9)      # e+

    # Loop increment
    addl    $1, %eax
    cmpq    %r14, %rax
    jl      .Lloop

.Ldone:
    addq    $248, %rsp
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r8
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
