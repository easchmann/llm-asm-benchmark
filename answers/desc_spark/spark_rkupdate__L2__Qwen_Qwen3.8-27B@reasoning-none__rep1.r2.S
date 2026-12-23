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
.LC0:
    .long 0x3fe00000    # low 32 bits of 1.0
    .long 0x40000000    # high 32 bits of 1.0
.LC1:
    .long 0x00000000    # low 32 bits of 0.5
    .long 0x3fe00000    # high 32 bits of 0.5

spark_rkupdate:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rax
    # 7 pushes = 56 bytes. +8 (return addr) = 64. Aligned.

    # Save integer args
    movq    %rdi, %r14        # r14 = n
    movq    %rsi, %r12        # r12 = s0
    movq    %rdx, %r13        # r13 = s
    # rcx = flux, keep in rcx

    # Check if n == 0
    testq   %r14, %r14
    je      .Ldone

    # Save float args to stack to free up XMM registers for data
    # Stack layout (offset from rsp after pushes):
    # -8(%rsp):   dt
    # -16(%rsp):  dx
    # -24(%rsp):  c1
    # -32(%rsp):  c2
    # -40(%rsp):  c3
    # -48(%rsp):  smalldens
    # -56(%rsp):  smalle
    
    movsd   %xmm0, -8(%rsp)   # dt
    movsd   %xmm1, -16(%rsp)  # dx
    movsd   %xmm2, -24(%rsp)  # c1
    movsd   %xmm3, -32(%rsp)  # c2
    movsd   %xmm4, -40(%rsp)  # c3
    movsd   %xmm5, -48(%rsp)  # smalldens
    movsd   %xmm6, -56(%rsp)  # smalle

    # Precompute theta = c3 * dt
    movsd   -40(%rsp), %xmm0  # c3
    movsd   -8(%rsp), %xmm1   # dt
    mulsd   %xmm0, %xmm1      # xmm1 = theta
    movsd   %xmm1, -64(%rsp)  # save theta

    # Precompute inv_dx = 1.0 / dx
    movsd   -16(%rsp), %xmm0  # dx
    movsd   .LC0, %xmm1       # 1.0
    divsd   %xmm0, %xmm1      # xmm1 = 1.0 / dx
    movsd   %xmm1, -72(%rsp)  # save inv_dx

    xorl    %eax, %eax        # i = 0

.Lloop:
    movslq  %eax, %r8         # r8 = i (64-bit)
    imulq   $48, %r8          # r8 = i * 48

    # --- Load from s0[i] ---
    leaq    (%r12, %r8), %rbx    # rbx = &s0[i*6]
    movsd   (%rbx),        %xmm0   # rho0
    movsd   8(%rbx),       %xmm1   # vx0
    movsd   16(%rbx),      %xmm2   # vy0
    movsd   24(%rbx),      %xmm3   # vz0
    movsd   32(%rbx),      %xmm4   # E0

    # --- Load from s[i] ---
    leaq    (%r13, %r8), %r9     # r9 = &s[i*6]
    movsd   (%r9),        %xmm5   # rho_s
    movsd   8(%r9),       %xmm6   # vx_s
    movsd   16(%r9),      %xmm7   # vy_s
    movsd   24(%r9),      %xmm8   # vz_s
    movsd   32(%r9),      %xmm9   # E_s

    # Compute U^0 components:
    # rho0 is xmm0
    # mx0 = rho0 * vx0
    movsd   %xmm0, %xmm10
    mulsd   %xmm1, %xmm10         # xmm10 = mx0
    # my0 = rho0 * vy0
    movsd   %xmm0, %xmm11
    mulsd   %xmm2, %xmm11         # xmm11 = my0
    # mz0 = rho0 * vz0
    movsd   %xmm0, %xmm12
    mulsd   %xmm3, %xmm12         # xmm12 = mz0
    # E0_total = rho0 * E0
    movsd   %xmm0, %xmm13
    mulsd   %xmm4, %xmm13         # xmm13 = E0_total

    # Compute U^s components:
    # rho_s is xmm5
    # mxs = rho_s * vx_s
    movsd   %xmm5, %xmm14
    mulsd   %xmm6, %xmm14         # xmm14 = mxs
    # mys = rho_s * vy_s
    movsd   %xmm5, %xmm15
    mulsd   %xmm7, %xmm15         # xmm15 = mys
    # mzs = rho_s * vz_s
    movsd   %xmm5, %xmm1
    mulsd   %xmm8, %xmm1          # xmm1 = mzs
    # Es_total = rho_s * E_s
    movsd   %xmm5, %xmm2
    mulsd   %xmm9, %xmm2          # xmm2 = Es_total

    # Now we have:
    # U0: rho0 (xmm0), mx0 (xmm10), my0 (xmm11), mz0 (xmm12), E0t (xmm13)
    # Us: rho_s (xmm5), mxs (xmm14), mys (xmm15), mzs (xmm1), Es_t (xmm2)

    # Load flux values for face i (left) and face i+1 (right)
    # flux has 5*(n+1) elements.
    # Face i starts at flux + i*5*8 = flux + i*40
    # Face i+1 starts at flux + (i+1)*40 = flux + i*40 + 40
    # We need components 0 (mass), 1 (x-mom), 2 (y-mom), 3 (z-mom), 4 (energy)
    # Let's compute base pointer for face i
    movq    %r8, %rax
    imulq   $40, %rax             # rax = i * 40
    leaq    (%rcx, %rax), %rbx    # rbx = &flux[i*5]
    
    # Load F^- components
    movsd   (%rbx),        %xmm3   # Fm_minus
    movsd   8(%rbx),       %xmm4   # Fx_minus
    movsd   16(%rbx),      %xmm6   # Fy_minus
    movsd   24(%rbx),      %xmm7   # Fz_minus
    movsd   32(%rbx),      %xmm8   # Fe_minus

    # Load F^+ components (rbx + 40)
    movsd   40(%rbx),      %xmm9   # Fm_plus
    movsd   48(%rbx),      %xmm10  # Fx_plus
    movsd   56(%rbx),      %xmm11  # Fy_plus
    movsd   64(%rbx),      %xmm12  # Fz_plus
    movsd   72(%rbx),      %xmm13  # Fe_plus

    # Compute DF components: (F^+ - F^-) * inv_dx
    # inv_dx is in -72(%rsp)
    
    # Dm = (Fm_plus - Fm_minus) * inv_dx
    subsd   %xmm3, %xmm9    # xmm9 = Fm_plus - Fm_minus
    movsd   -72(%rsp), %xmm3
    mulsd   %xmm3, %xmm9    # xmm9 = Dm

    # Dx = (Fx_plus - Fx_minus) * inv_dx
    subsd   %xmm4, %xmm10   # xmm10 = Fx_plus - Fx_minus
    movsd   -72(%rsp), %xmm4
    mulsd   %xmm4, %xmm10   # xmm10 = Dx

    # Dy = (Fy_plus - Fy_minus) * inv_dx
    subsd   %xmm6, %xmm11   # xmm11 = Fy_plus - Fy_minus
    movsd   -72(%rsp), %xmm6
    mulsd   %xmm6, %xmm11   # xmm11 = Dy

    # Dz = (Fz_plus - Fz_minus) * inv_dx
    subsd   %xmm7, %xmm12   # xmm12 = Fz_plus - Fz_minus
    movsd   -72(%rsp), %xmm7
    mulsd   %xmm7, %xmm12   # xmm12 = Dz

    # De = (Fe_plus - Fe_minus) * inv_dx
    subsd   %xmm8, %xmm13   # xmm13 = Fe_plus - Fe_minus
    movsd   -72(%rsp), %xmm8
    mulsd   %xmm8, %xmm13   # xmm13 = De

    # Now compute U = a U^0 + b U^s + theta * (-DF)
    # a = c1 (-24(%rsp)), b = c2 (-32(%rsp)), theta = -64(%rsp)
    
    # rho~ = a*rho0 + b*rho_s + theta*(-Dm)
    movsd   -24(%rsp), %xmm0 # a
    movsd   %xmm0, %xmm0     # a is in xmm0? No, a is in xmm0 from load.
    # Wait, I loaded a into xmm0. But rho0 was in xmm0. I overwrote rho0.
    # I need rho0. It's lost.
    # I saved rho0 in xmm0 initially, but then I used xmm0 for a.
    # I need to save rho0, rho_s, mx0, etc. to stack before using xmm0-2 for constants.
    
    # Let's save all U0 and Us values to stack first.
    # I'll do this at the beginning of the loop after loading.
    
    # I will restructure the code to save U0 and Us to stack immediately after computation.
    
    # ... (This is getting very complex to do in one go. I will write the final clean version.)

.Ldone:
    addq    $56, %rsp
    popq    %rax
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
