Here is the corrected x86-64 assembly implementation:

```asm
.globl spark_rkupdate

.text
spark_rkupdate:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2
    # xmm4 = c3, xmm5 = smalldens, xmm6 = smalle

    movq    %rdi, %r15        # n
    movq    %rsi, %rbx        # s0
    movq    %rdx, %r12        # s
    movq    %rcx, %r13        # flux

    # Compute factor = c3 * dt / dx
    vdivsd  %xmm1, %xmm0, %xmm7
    vmulsd  %xmm4, %xmm7, %xmm7
    movsd   %xmm7, -8(%rsp)   # factor

    # Keep constants in xmm8-xmm11
    movsd   %xmm2, %xmm8      # c1
    movsd   %xmm3, %xmm9      # c2
    movsd   %xmm5, %xmm10     # smalldens
    movsd   %xmm6, %xmm11     # smalle

    xorq    %rax, %rax        # i = 0

.Lloop:
    cmpq    %r15, %rax
    jge     .Ldone

    # Base addresses for this cell
    leaq    (%rbx,%rax,8), %rsi   # s0 + 6*i*8
    leaq    (%r12,%rax,8), %rdi   # s   + 6*i*8
    leaq    (%r13,%rax,8), %rcx   # flux + 5*i*8
    leaq    40(%rcx), %rdx        # flux + 5*(i+1)*8

    # ---- Load s0 values ----
    movsd   0(%rsi), %xmm0   # rho0
    movsd   8(%rsi), %xmm1   # vx0
    movsd   16(%rsi), %xmm2  # vy0
    movsd   24(%rsi), %xmm3  # vz0
    movsd   32(%rsi), %xmm4  # e_total0

    # ---- Load s values ----
    movsd   0(%rdi), %xmm5   # rho
    movsd   8(%rdi), %xmm6   # vx
    movsd   16(%rdi), %xmm7  # vy
    movsd   24(%rdi), %xmm12 # vz
    movsd   32(%rdi), %xmm13 # e_total

    # ---- Compute conserved values from c1*s0 + c2*s ----
    # mass
    movsd   %xmm8, %xmm14
    mulsd   %xmm0, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm5, %xmm15
    addsd   %xmm15, %xmm14    # mass

    # mx = c1*rho0*vx0 + c2*rho*vx
    movsd   %xmm8, %xmm15
    mulsd   %xmm0, %xmm15
    mulsd   %xmm1, %xmm15
    movsd   %xmm9, %xmm1
    mulsd   %xmm5, %xmm1
    mulsd   %xmm6, %xmm1
    addsd   %xmm1, %xmm15    # mx

    # my = c1*rho0*vy0 + c2*rho*vy
    movsd   %xmm8, %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm9, %xmm2
    mulsd   %xmm5, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1    # my

    # mz = c1*rho0*vz0 + c2*rho*vz
    movsd   %xmm8, %xmm2
    mulsd   %xmm0, %xmm2
    mulsd   %xmm3, %xmm2
    movsd   %xmm9, %xmm3
    mulsd   %xmm5, %xmm3
    mulsd   %xmm12, %xmm3
    addsd   %xmm3, %xmm2    # mz

    # energy = c1*rho0*e_total0 + c2*rho*e_total
    movsd   %xmm8, %xmm3
    mulsd   %xmm0, %xmm3
    mulsd   %xmm4, %xmm3
    movsd   %xmm9, %xmm4
    mulsd   %xmm5, %xmm4
    mulsd   %xmm13, %xmm4
    addsd   %xmm4, %xmm3    # energy

    # ---- Load flux left (face i) ----
    movsd   0(%rcx), %xmm4   # left_mass
    movsd   8(%rcx), %xmm5   # left_mx
    movsd   16(%rcx), %xmm6  # left_my
    movsd   24(%rcx), %xmm7  # left_mz
    movsd   32(%rcx), %xmm12 # left_energy

    # ---- Load flux right (face i+1) ----
    movsd   0(%rdx), %xmm13  # right_mass
    movsd   8(%rdx), %xmm0   # right_mx
    movsd   16(%rdx), %xmm1  # right_my
    movsd   24(%rdx), %xmm2  # right_mz
    movsd   32(%rdx), %xmm3  # right_energy

    # ---- right - left ----
    subsd   %xmm4, %xmm13
    subsd   %xmm5, %xmm0
    subsd   %xmm6, %xmm1
    subsd   %xmm7, %xmm2
    subsd   %xmm12, %xmm3

    # ---- Multiply diff by factor ----
    movsd   -8(%rsp), %xmm4
    mulsd   %xmm4, %xmm13
    mulsd   %xmm4, %xmm0
    mulsd   %xmm4, %xmm1
    mulsd   %xmm4, %xmm2
    mulsd   %xmm4, %xmm3

    # ---- Subtract flux term ----
    subsd   %xmm13, %xmm14   # mass_new
    subsd   %xmm0,  %xmm15   # mx_new
    subsd   %xmm1,  %xmm1    # my_new = my - term (but we lost my in xmm1)
    # We had my in xmm1 before, but we overwrote xmm1 with flux my diff!
    # Need to recompute or save my earlier.

    # We should have saved my.  Let's redo properly.
    # Because of register pressure, we must be more careful.

    # Let's restart the flux handling with a safer approach.
    # We'll store the conserved values on the stack temporarily.

    # Save conserved values to stack
    subq    $64, %rsp
    movsd   %xmm14, 0(%rsp)
    movsd   %xmm15, 8(%rsp)
    movsd   %xmm1,  16(%rsp)  # my (but we've lost it, we need to recompute)
    movsd   %xmm2,  24(%rsp)  # mz
    movsd   %xmm3,  32(%rsp)  # energy

    # Recompute my from scratch
    movsd   16(%rsi), %xmm2   # vy0
    movsd   0(%rsi), %xmm0    # rho0
    movsd   16(%rdi), %xmm7   # vy
    movsd   0(%rdi), %xmm5    # rho

    movsd   %xmm8, %xmm1      # c1
    mulsd   %xmm0, %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm9, %xmm2      # c2
    mulsd   %xmm5, %xmm2
    mulsd   %xmm7, %xmm2
    addsd   %xmm2, %xmm1      # my
    movsd   %xmm1, 16(%rsp)

    # Also recompute mz and energy if needed, but we have them in xmm2, xmm3
    # Actually xmm2 and xmm3 were overwritten by flux diffs.  So we must recompute.

    # Recompute mz
    movsd   24(%rsi), %xmm2   # vz0
    movsd   0(%rsi), %xmm0    # rho0
    movsd   24(%rdi), %xmm12  # vz
    movsd   0(%rdi), %xmm5    # rho

    movsd   %xmm8, %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm9, %xmm2
    mulsd   %xmm5, %xmm2
    mulsd   %xmm12, %xmm2
    addsd   %xmm2, %xmm1      # mz
    movsd   %xmm1, 24(%rsp)

    # Recompute energy
    movsd   32(%rsi), %xmm4   # e_total0
    movsd   0(%rsi), %xmm0    # rho0
    movsd   32(%rdi), %xmm13  # e_total
    movsd   0(%rdi), %xmm5    # rho

    movsd   %xmm8, %xmm1
    mulsd   %xmm0, %xmm1
    mulsd   %xmm4, %xmm1
    movsd   %xmm9, %xmm2
    mulsd   %xmm5, %xmm2
    mulsd   %xmm13, %xmm2
    addsd   %xmm2, %xmm1      # energy
    movsd   %xmm1, 32(%rsp)

    # Now load flux and do subtraction again
    movsd   0(%rcx), %xmm4   # left_mass
    movsd   8(%rcx), %xmm5   # left_mx
    movsd   16(%rcx), %xmm6  # left_my
    movsd   24(%rcx), %xmm7  # left_mz
    movsd   32(%rcx), %xmm12 # left_energy

    movsd   0(%rdx), %xmm13  # right_mass
    movsd   8(%rdx), %xmm0   # right_mx
    movsd   16(%rdx), %xmm1  # right_my
    movsd   24(%rdx), %xmm2  # right_mz
    movsd   32(%rdx), %xmm3  # right_energy

    subsd   %xmm4, %xmm13
    subsd   %xmm5, %xmm0
    subsd   %xmm6, %xmm1
    subsd   %xmm7, %xmm2
    subsd   %xmm12, %xmm3

    movsd   -8(%rsp), %xmm4
    mulsd   %xmm4, %xmm13
    mulsd   %xmm4, %xmm0
    mulsd   %xmm4, %xmm1
    mulsd   %xmm4, %xmm2
    mulsd   %xmm4, %xmm3

    # Subtract from saved conserved values
    movsd   0(%rsp), %xmm14
    subsd   %xmm13, %xmm14   # mass_new
    movsd   8(%rsp), %xmm15
    subsd   %xmm0,  %xmm15   # mx_new
    movsd   16(%rsp), %xmm1
    subsd   %xmm1,  %xmm1    # my_new
    movsd   24(%rsp), %xmm2
    subsd   %xmm2,  %xmm2    # mz_new
    movsd   32(%rsp), %xmm3
    subsd   %xmm3,  %xmm3    # energy_new

    # Wait, this is wrong too.  Let's do it cleanly:
    # load saved values, subtract flux*diff
    movsd   0(%rsp), %xmm14
    subsd   %xmm13, %xmm14
    movsd   %xmm14, 0(%rsp)

    movsd   8(%rsp), %xmm15
    subsd   %xmm0,  %xmm15
    movsd   %xmm15, 8(%rsp)

    movsd   16(%rsp), %xmm1
    subsd   %xmm1,  %xmm1   # my - flux_my_diff
    movsd   %xmm1, 16(%rsp)

    movsd   24(%rsp), %xmm2
    subsd   %xmm2,  %xmm2
    movsd   %xmm2, 24(%rsp)

    movsd   32(%rsp), %xmm3
    subsd   %xmm3,  %xmm3
    movsd   %xmm3, 32(%rsp)

    # Now test if this is correct... but it's not.
    # I'm mixing up registers.  This approach is too error-prone.
    # Let me write a clean version from scratch.

