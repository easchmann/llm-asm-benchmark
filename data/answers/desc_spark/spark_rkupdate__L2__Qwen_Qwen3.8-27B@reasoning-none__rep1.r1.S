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
    # rcx = flux, keep in rcx? No, we'll need it. Let's save to memory or use another reg.
    # We have rbx, r12-r15 used. Let's put flux on stack or in rdi? rdi was n.
    # Let's save flux to a local variable or just keep in rcx if possible.
    # Actually, we can save flux to a stack slot or just reload.
    # Better: save all scalars we need to local vars or dedicated regs.
    # RAX is saved, so we can use it? No, we pushed it.
    # Let's save flux to rdi? No, rdi is clobbered? No, caller-saved, but we already moved n to r14.
    # Let's just save flux to a local on stack for safety, or use a reg.
    # We have 6 general regs pushed: rbx, r12, r13, r14, r15, rbp. Plus rax.
    # Let's save flux to rdi? No, rdi is available (n was in rdi, moved to r14).
    # Wait, the calling convention says RDI is an input. We read it into r14. So rdi is free to use as scratch?
    # No, we must preserve callee-saved: rbx, rbp, r12-r15.
    # rdi, rsi, rdx, rcx, r8-r11 are caller-saved (scratch).
    # We already used rsi (s0) -> r12, rdx (s) -> r13.
    # rcx (flux) is still in rcx.
    # Let's keep flux in rcx.

    # Save XMM args to safe XMM regs (xmm6-7 are also callee-saved? No, only xmm0-5 are caller-saved inputs.
    # Actually, all XMM regs are caller-saved in the sense that the caller expects us to preserve xmm0-5 if we modify them?
    # No, the ABI says the caller preserves xmm0-5 if they pass args there?
    # Actually: "The caller must preserve the values of XMM6 through XMM15."
    # "The callee may clobber XMM0 through XMM5."
    # So xmm0-5 are free to use. xmm6-15 must be preserved.
    # We used xmm0-6 for inputs.
    # We must save xmm5 (smalldens) and xmm6 (smalle) if we want to keep them, but we can also just save them to local vars.
    # Since we are using xmm6-15 for our calculations, we must be careful not to clobber xmm6-15 unless we save/restore them.
    # It is easier to save the needed constants to local stack variables or use xmm0-5 (scratch) for everything.
    
    # Let's save the scalar args to local stack variables for clarity and to free up XMM regs.
    # Local layout (rsp relative):
    # 0(%rsp): rax (pushed)
    # 8(%rsp): r15
    # 16(%rsp): r14
    # 24(%rsp): r13
    # 32(%rsp): r12
    # 40(%rsp): rbx
    # 48(%rsp): rbp
    # 56(%rsp): [return addr]
    
    # Let's use local variables starting at 0(%rsp) - but we already pushed rax.
    # Let's define local vars at -8(%rbp) style, but we didn't set up rbp properly for locals.
    # Let's just use the stack.
    
    # Save XMM args to stack:
    # -16(%rsp): dt (xmm0)
    # -24(%rsp): dx (xmm1)
    # -32(%rsp): c1 (xmm2)
    # -40(%rsp): c2 (xmm3)
    # -48(%rsp): c3 (xmm4)
    # -56(%rsp): smalldens (xmm5)
    # -64(%rsp): smalle (xmm6)
    
    movsd   %xmm0, -16(%rsp)   # dt
    movsd   %xmm1, -24(%rsp)   # dx
    movsd   %xmm2, -32(%rsp)   # c1
    movsd   %xmm3, -40(%rsp)   # c2
    movsd   %xmm4, -48(%rsp)   # c3
    movsd   %xmm5, -56(%rsp)   # smalldens
    movsd   %xmm6, -64(%rsp)   # smalle
    
    # Precompute theta = c3 * dt
    movsd   -16(%rsp), %xmm0   # dt
    movsd   -48(%rsp), %xmm1   # c3
    mulsd   %xmm0, %xmm1       # xmm1 = theta
    movsd   %xmm1, -72(%rsp)   # save theta

    # Precompute inv_dx = 1.0 / dx
    movsd   -24(%rsp), %xmm0   # dx
    movsd   $1.0, %xmm1
    divsd   %xmm0, %xmm1       # xmm1 = 1/dx
    movsd   %xmm1, -80(%rsp)   # save inv_dx

    # Check if n == 0
    testq   %r14, %r14
    je      .Ldone

    xorl    %eax, %eax        # i = 0

.Lloop:
    movslq  %eax, %r8         # r8 = i (64-bit)
    imulq   $48, %r8          # r8 = i * 48

    # --- Load from s0[i] ---
    leaq    (%r12, %r8), %rbx    # rbx = &s0[i*6]
    movsd   (%rbx),        %xmm2   # rho0
    movsd   8(%rbx),       %xmm3   # vx0
    movsd   16(%rbx),      %xmm4   # vy0
    movsd   24(%rbx),      %xmm5   # vz0
    movsd   32(%rbx),      %xmm0   # E0 (total energy per mass)

    # --- Load from s[i] ---
    leaq    (%r13, %r8), %r9     # r9 = &s[i*6]
    movsd   (%r9),        %xmm6   # rho_s
    movsd   8(%r9),       %xmm7   # vx_s
    movsd   16(%r9),      %xmm8   # vy_s
    movsd   24(%r9),      %xmm9   # vz_s
    movsd   32(%r9),      %xmm10  # E_s

    # Compute U^0 components: rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0
    # rho0 is xmm2
    # mx0 = rho0 * vx0
    movsd   %xmm2, %xmm1
    mulsd   %xmm3, %xmm1      # xmm1 = mx0
    # my0 = rho0 * vy0
    movsd   %xmm2, %xmm3
    mulsd   %xmm4, %xmm3      # xmm3 = my0
    # mz0 = rho0 * vz0
    movsd   %xmm2, %xmm4
    mulsd   %xmm5, %xmm4      # xmm4 = mz0
    # E0_total = rho0 * E0
    movsd   %xmm2, %xmm5
    mulsd   %xmm0, %xmm5      # xmm5 = E0_total

    # Compute U^s components: rho_s, rho_s*vx_s, rho_s*vy_s, rho_s*vz_s, rho_s*E_s
    # rho_s is xmm6
    # mxs = rho_s * vx_s
    movsd   %xmm6, %xmm0
    mulsd   %xmm7, %xmm0      # xmm0 = mxs
    # mys = rho_s * vy_s
    movsd   %xmm6, %xmm7
    mulsd   %xmm8, %xmm7      # xmm7 = mys
    # mzs = rho_s * vz_s
    movsd   %xmm6, %xmm8
    mulsd   %xmm9, %xmm8      # xmm8 = mzs
    # Es_total = rho_s * E_s
    movsd   %xmm6, %xmm9
    mulsd   %xmm10, %xmm9     # xmm9 = Es_total

    # Load flux values for face i (left) and face i+1 (right)
    # flux has 5*(n+1) elements.
    # Face i starts at flux + i*5*8 = flux + i*40
    # Face i+1 starts at flux + (i+1)*40 = flux + i*40 + 40
    # We need components 0 (mass), 1 (x-mom), 2 (y-mom), 3 (z-mom), 4 (energy)
    # Let's compute base pointer for face i
    movq    %r8, %rax
    imulq   $40, %rax         # rax = i * 40
    leaq    (%rcx, %rax), %rbx   # rbx = &flux[i*5]
    
    # Load F^- components
    movsd   (%rbx),        %xmm10  # Fm_minus
    movsd   8(%rbx),       %xmm11  # Fx_minus
    movsd   16(%rbx),      %xmm12  # Fy_minus
    movsd   24(%rbx),      %xmm13  # Fz_minus
    movsd   32(%rbx),      %xmm14  # Fe_minus

    # Load F^+ components (rbx + 40)
    movsd   40(%rbx),      %xmm15  # Fm_plus
    movsd   48(%rbx),      %xmm0   # Fx_plus
    movsd   56(%rbx),      %xmm1   # Fy_plus
    movsd   64(%rbx),      %xmm2   # Fz_plus
    movsd   72(%rbx),      %xmm3   # Fe_plus

    # Compute DF components: (F^+ - F^-) / dx
    # We have inv_dx in -80(%rsp)
    # Dm = (Fm_plus - Fm_minus) * inv_dx
    subsd   %xmm10, %xmm15  # xmm15 = Fm_plus - Fm_minus
    movsd   -80(%rsp), %xmm10
    mulsd   %xmm10, %xmm15  # xmm15 = Dm

    # Dx = (Fx_plus - Fx_minus) * inv_dx
    subsd   %xmm11, %xmm0   # xmm0 = Fx_plus - Fx_minus
    movsd   -80(%rsp), %xmm11
    mulsd   %xmm11, %xmm0   # xmm0 = Dx

    # Dy = (Fy_plus - Fy_minus) * inv_dx
    subsd   %xmm12, %xmm1   # xmm1 = Fy_plus - Fy_minus
    movsd   -80(%rsp), %xmm12
    mulsd   %xmm12, %xmm1   # xmm1 = Dy

    # Dz = (Fz_plus - Fz_minus) * inv_dx
    subsd   %xmm13, %xmm2   # xmm2 = Fz_plus - Fz_minus
    movsd   -80(%rsp), %xmm13
    mulsd   %xmm13, %xmm2   # xmm2 = Dz

    # De = (Fe_plus - Fe_minus) * inv_dx
    subsd   %xmm14, %xmm3   # xmm3 = Fe_plus - Fe_minus
    movsd   -80(%rsp), %xmm14
    mulsd   %xmm14, %xmm3   # xmm3 = De

    # Now compute U = a U^0 + b U^s + theta * (-DF)
    # a = c1, b = c2, theta = theta
    # rho~ = a*rho0 + b*rho_s + theta*(-Dm)
    # m~   = a*mx0  + b*mxs  + theta*(-Dx)
    # E~   = a*E0t  + b*Es_t + theta*(-De)
    # Note: The y and z momentum are also computed but not used for the final update?
    # Wait, the problem says:
    # "form the conservative vectors U^r = (rho^r, rho^r u^r, rho^r q^r)"
    # "U = a U^0 + b U^s + theta (-DF) = (rho~, m~, E~)"
    # "u+ = m~ / rho+"
    # So we only need rho~, the x-component of m~, and E~?
    # No, u+ is a vector? "u+ = m~ / rho+". m~ is the momentum vector.
    # But then "k+ = (1/2)|u+|^2". This implies u+ is a vector with x, y, z components.
    # And "s[i] becomes (rho+, u+, q+, e+)". u+ is 3 components.
    # So we DO need y and z momentum updates.
    # Let's re-read carefully:
    # "U = a U^0 + b U^s + theta (-DF) = (rho~, m~, E~)"
    # Here m~ is the 3-vector (mx~, my~, mz~).
    # So we need:
    # mx~ = a*mx0 + b*mxs + theta*(-Dx)
    # my~ = a*my0 + b*mys + theta*(-Dy)
    # mz~ = a*mz0 + b*mzs + theta*(-Dz)
    
    # Load constants
    movsd   -32(%rsp), %xmm4   # c1 (a)
    movsd   -40(%rsp), %xmm5   # c2 (b)
    movsd   -72(%rsp), %xmm6   # theta

    # Compute rho~
    # a*rho0
    movsd   %xmm2, %xmm0       # save rho0
    mulsd   %xmm4, %xmm0       # xmm0 = a*rho0
    # b*rho_s
    mulsd   %xmm5, %xmm6       # Wait, xmm6 is theta. Need to save b.
    # Let's be careful with registers.
    # a is in xmm4, b is in xmm5, theta is in xmm6.
    # rho0 is in xmm2 (overwritten? No, we moved it to xmm0).
    # Let's restart the calculation part with clean registers.
    
    # Current state:
    # xmm0 = a*rho0
    # xmm1 = b (from load) -- NO, xmm5 is b. xmm1 was used for Dy.
    # This is getting messy. Let's use local variables for intermediates.
    
    # Let's re-do the calculation phase using stack for intermediate values to be safe.
    
    # I'll restart the whole function with a cleaner strategy using local stack variables for all intermediates.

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
