    .text
    .globl spark_rkupdate
    .p2align 4
    .type   spark_rkupdate, @function

spark_rkupdate:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $56, %rsp

    # Arguments:
    # %rdi = n
    # %rsi = s0
    # %rdx = s
    # %rcx = flux
    # %rd8 = dt
    # %rd9 = dx
    # %xmm0 = c1
    # %xmm1 = c2
    # %xmm2 = c3
    # %xmm3 = smalldens
    # %xmm4 = smalle

    # Save constants to stack (since we clobber xmm regs)
    movsd   %xmm0, (%rsp)           # [rsp+0]  = c1
    movsd   %xmm1, 8(%rsp)          # [rsp+8]  = c2
    movsd   %xmm2, 16(%rsp)         # [rsp+16] = c3
    movsd   %xmm3, 24(%rsp)         # [rsp+24] = smalldens
    movsd   %xmm4, 32(%rsp)         # [rsp+32] = smalle

    # factor = c3 * dt / dx
    # dt is in %xmm5? No, System V: floating point args in xmm0-xmm7.
    # Wait, the spec says: void spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1, double c2, double c3, double smalldens, double smalle)
    # System V ABI: first 6 integer args in rdi, rsi, rdx, rcx, r8, r9.
    # Floating point args go in xmm0, xmm1, xmm2, ...
    # But we have 5 integers then 6 doubles.
    # Integers: n(rdi), s0(rsi), s(rdx), flux(rcx), dt(r8), dx(r9)
    # Doubles: c1(xmm0), c2(xmm1), c3(xmm2), smalldens(xmm3), smalle(xmm4), ... wait, there are 6 doubles.
    # The function signature: (long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1, double c2, double c3, double smalldens, double smalle)
    # Integers: n, s0, s, flux, dt, dx (6 integers) -> rdi, rsi, rdx, rcx, r8, r9
    # Doubles: c1, c2, c3, smalldens, smalle (5 doubles) -> xmm0, xmm1, xmm2, xmm3, xmm4
    # So:
    # xmm0 = c1
    # xmm1 = c2
    # xmm2 = c3
    # xmm3 = smalldens
    # xmm4 = smalle
    # dt is in r8 (as a double stored in register, but passed as integer arg slot? No, dt is double.
    # Wait: "long n" is int. "double dt" is float.
    # The first 6 arguments are: n(long), s0(ptr), s(ptr), flux(ptr), dt(double), dx(double).
    # System V: integer args: n, s0, s, flux -> rdi, rsi, rdx, rcx.
    # Floating point args: dt, dx -> xmm0, xmm1.
    # Then next arguments: c1, c2, c3, smalldens, smalle.
    # Are these floating point? Yes, they are double.
    # So the floating point args are: dt, dx, c1, c2, c3, smalldens, smalle.
    # That's 7 doubles. They go in xmm0-xmm7.
    # So:
    # xmm0 = dt
    # xmm1 = dx
    # xmm2 = c1
    # xmm3 = c2
    # xmm4 = c3
    # xmm5 = smalldens
    # xmm6 = smalle
    # Integer args:
    # rdi = n
    # rsi = s0
    # rdx = s
    # rcx = flux

    # Let's re-verify.
    # Prototype: void spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1, double c2, double c3, double smalldens, double smalle)
    # Integer registers: rdi, rsi, rdx, rcx, r8, r9.
    # Floating point registers: xmm0, xmm1, xmm2, xmm3, xmm4, xmm5, xmm6, xmm7.
    # The arguments in order:
    # 1. n (long) -> rdi
    # 2. s0 (ptr) -> rsi
    # 3. s (ptr) -> rdx
    # 4. flux (ptr) -> rcx
    # 5. dt (double) -> xmm0
    # 6. dx (double) -> xmm1
    # 7. c1 (double) -> xmm2
    # 8. c2 (double) -> xmm3
    # 9. c3 (double) -> xmm4
    # 10. smalldens (double) -> xmm5
    # 11. smalle (double) -> xmm6

    # So my initial saving was wrong.
    # Let's fix the saving.

    # Reload constants with correct registers.
    movsd   %xmm2, (%rsp)           # [rsp+0]  = c1
    movsd   %xmm3, 8(%rsp)          # [rsp+8]  = c2
    movsd   %xmm4, 16(%rsp)         # [rsp+16] = c3
    movsd   %xmm5, 24(%rsp)         # [rsp+24] = smalldens
    movsd   %xmm6, 32(%rsp)         # [rsp+32] = smalle

    # factor = c3 * dt / dx
    # dt = xmm0, dx = xmm1, c3 = xmm4
    movsd   %xmm0, %xmm7            # xmm7 = dt
    divsd   %xmm1, %xmm7            # xmm7 = dt/dx
    mulsd   %xmm4, %xmm7            # xmm7 = c3*dt/dx
    movsd   %xmm7, 40(%rsp)         # [rsp+40] = factor

    # Save pointers and n
    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = s0
    movq    %rdx, %r14              # r14 = s
    movq    %rcx, %r15              # r15 = flux

    # 0.5 constant. We need to load it.
    # We can use a movapd or just compute it.
    # Since we don't have a constant in memory, let's create one on stack or use a trick.
    # Actually, we can just use 0.5 = 2^-1.
    # We can do: movaps, etc. Or just use a scalar.
    # Let's store 0.5 on the stack.
    # The binary representation of 0.5 is 0x3FE0000000000000.
    # We can use:
    # movabs $0x3FE0000000000000, %rax
    # movsd %rax, 48(%rsp)  # But movsd takes double, not int64 directly in all assemblers?
    # In GAS, `movsd %rax, (%rsp)` might not work for 128-bit? No, it's 64-bit.
    # Actually, `movsd` is for 64-bit double.
    # Let's use `movq` to store the bits, then `movsd` to load? No, `movsd` from memory.
    # Let's just put 0.5 on the stack.
    # But we can also just do `divsd` or `mulsd` with 2.0 and then div?
    # Simpler: store 0.5 on stack.
    movl    $0x3FE00000, %eax
    movl    $0x00000000, %ecx
    # Pack into qword?
    # Easier: use `subpd` or something? No.
    # Let's use `mulsd` with a precomputed 0.5.
    # How to load 0.5?
    # We can use:
    # xorpd %xmm0, %xmm0
    # addsd $1.0, %xmm0  # 1.0
    # divsd $2.0, %xmm0  # 0.5
    # But immediates in divsd? `divsd $2.0, %xmm0` is valid in GAS?
    # Yes, `divsd $2.0, %xmm0` works in modern GAS.
    # Let's do that.
    xorpd   %xmm7, %xmm7
    addsd   $1.0, %xmm7
    divsd   $2.0, %xmm7            # xmm7 = 0.5

.Lloop:
    cmpq    %r12, %rax
    jge     .Ldone

    movq    %rax, %rbx
    imulq   $48, %rbx              # rbx = i * 48 (offset in s0 and s)
    imulq   $40, %rax              # rax = i * 40 (offset in flux for face i)
    # rax is now i*40. We need face i and face i+1.
    # Face i: offset = i*40
    # Face i+1: offset = (i+1)*40 = i*40 + 40
    # But rax was i. We overwrote it.
    # Let's use r11 for i*40.
    movq    %rbx, %r11
    # Wait, rbx is i*48. We need i*40.
    # Let's recalc.
    movq    %r12, %r11             # r11 = n? No, r12 is n.
    # Let's use a different register for the index.
    # Let's restart the loop setup.

    # I will rewrite the loop body carefully.

    # Let's assume %rax is the loop index i.
    # i is in %rax.
    # offset_s0 = i * 48
    # offset_s  = i * 48
    # offset_flux_left = i * 40
    # offset_flux_right = (i+1) * 40 = i*40 + 40

    movq    %rax, %rbx
    imulq   $48, %rbx              # rbx = i * 48
    movq    %rax, %r11
    imulq   $40, %r11              # r11 = i * 40

    # === LOAD DATA ===
    # s0[i]: rho0, u0, v0, w0, e0, ie0
    # s[i]: rho, u, v, w, e, ie
    # flux_left: [m, mx, my, mz, e] at r11
    # flux_right: [m, mx, my, mz, e] at r11+40

    # We will compute the 5 conserved quantities:
    # M = c1*rho0 + c2*rho - factor*(flux_m_right - flux_m_left)
    # X = c1*(rho0*u0) + c2*(rho*u) - factor*(flux_mx_right - flux_mx_left)
    # Y = c1*(rho0*v0) + c2*(rho*v) - factor*(flux_my_right - flux_my_left)
    # Z = c1*(rho0*w0) + c2*(rho*w) - factor*(flux_mz_right - flux_mz_left)
    # E = c1*(rho0*e0) + c2*(rho*e) - factor*(flux_e_right - flux_e_left)

    # We need to be careful with xmm clobbering.
    # We have 5 values to compute.
    # Let's use xmm0-xmm4 for intermediate results if possible, but we need to load many things.

    # Helper: load 0.5 is in xmm7.

    # Let's compute each component.

    # --- MASS ---
    movsd   (%r13,%rbx), %xmm0     # xmm0 = rho0
    movsd   (%r14,%rbx), %xmm1     # xmm1 = rho
    movsd   (%r15,%r11), %xmm2     # xmm2 = flux_m_left
    movsd   40(%r15,%r11), %xmm3   # xmm3 = flux_m_right
    subsd   %xmm2, %xmm3           # xmm3 = flux_m_right - flux_m_left
    mulsd   40(%rsp), %xmm3        # xmm3 = factor * (flux_m_r - flux_m_l)
    mulsd   (%rsp), %xmm0          # xmm0 = c1 * rho0
    mulsd   8(%rsp), %xmm1         # xmm1 = c2 * rho
    addsd   %xmm1, %xmm0           # xmm0 = c1*rho0 + c2*rho
    subsd   %xmm3, %xmm0           # xmm0 = M (mass)
    movsd   %xmm0, 48(%rsp)        # Store M temporarily (stack slot 48)

    # --- X-MOMENTUM ---
    movsd   8(%r13,%rbx), %xmm0    # xmm0 = u0
    mulsd   (%r13,%rbx), %xmm0     # xmm0 = rho0 * u0  (rho0 is still at [r13+rbx])
    movsd   8(%r14,%rbx), %xmm1    # xmm1 = u
    mulsd   (%r14,%rbx), %xmm1     # xmm1 = rho * u
    movsd   8(%r15,%r11), %xmm2    # xmm2 = flux_mx_left
    movsd   48(%r15,%r11), %xmm3   # xmm3 = flux_mx_right
    subsd   %xmm2, %xmm3           # xmm3 = flux_mx_r - flux_mx_l
    mulsd   40(%rsp), %xmm3        # xmm3 = factor * (...)
    mulsd   (%rsp), %xmm0          # xmm0 = c1 * (rho0*u0)
    mulsd   8(%rsp), %xmm1         # xmm1 = c2 * (rho*u)
    addsd   %xmm1, %xmm0           # xmm0 = ...
    subsd   %xmm3, %xmm0           # xmm0 = X
    movsd   %xmm0, 56(%rsp)        # Store X

    # --- Y-MOMENTUM ---
    movsd   16(%r13,%rbx), %xmm0   # xmm0 = v0
    mulsd   (%r13,%rbx), %xmm0     # xmm0 = rho0 * v0
    movsd   16(%r14,%rbx), %xmm1   # xmm1 = v
    mulsd   (%r14,%rbx), %xmm1     # xmm1 = rho * v
    movsd   16(%r15,%r11), %xmm2   # xmm2 = flux_my_left
    movsd   56(%r15,%r11), %xmm3   # xmm3 = flux_my_right
    subsd   %xmm2, %xmm3           # xmm3 = flux_my_r - flux_my_l
    mulsd   40(%rsp), %xmm3        # xmm3 = factor * (...)
    mulsd   (%rsp), %xmm0          # xmm0 = c1 * (rho0*v0)
    mulsd   8(%rsp), %xmm1         # xmm1 = c2 * (rho*v)
    addsd   %xmm1, %xmm0           # xmm0 = ...
    subsd   %xmm3, %xmm0           # xmm0 = Y
    movsd   %xmm0, 64(%rsp)        # Store Y

    # --- Z-MOMENTUM ---
    movsd   24(%r13,%rbx), %xmm0   # xmm0 = w0
    mulsd   (%r13,%rbx), %xmm0     # xmm0 = rho0 * w0
    movsd   24(%r14,%rbx), %xmm1   # xmm1 = w
    mulsd   (%r14,%rbx), %xmm1     # xmm1 = rho * w
    movsd   24(%r15,%r11), %xmm2   # xmm2 = flux_mz_left
    movsd   64(%r15,%r11), %xmm3   # xmm3 = flux_mz_right
    subsd   %xmm2, %xmm3           # xmm3 = flux_mz_r - flux_mz_l
    mulsd   40(%rsp), %xmm3        # xmm3 = factor * (...)
    mulsd   (%rsp), %xmm0          # xmm0 = c1 * (rho0*w0)
    mulsd   8(%rsp), %xmm1         # xmm1 = c2 * (rho*w)
    addsd   %xmm1, %xmm0           # xmm0 = ...
    subsd   %xmm3, %xmm0           # xmm0 = Z
    movsd   %xmm0, 72(%rsp)        # Store Z

    # --- ENERGY ---
    movsd   32(%r13,%rbx), %xmm0   # xmm0 = e0
    mulsd   (%r13,%rbx), %xmm0     # xmm0 = rho0 * e0
    movsd   32(%r14,%rbx), %xmm1   # xmm1 = e
    mulsd   (%r14,%rbx), %xmm1     # xmm1 = rho * e
    movsd   32(%r15,%r11), %xmm2   # xmm2 = flux_e_left
    movsd   72(%r15,%r11), %xmm3   # xmm3 = flux_e_right
    subsd   %xmm2, %xmm3           # xmm3 = flux_e_r - flux_e_l
    mulsd   40(%rsp), %xmm3        # xmm3 = factor * (...)
    mulsd   (%rsp), %xmm0          # xmm0 = c1 * (rho0*e0)
    mulsd   8(%rsp), %xmm1         # xmm1 = c2 * (rho*e)
    addsd   %xmm1, %xmm0           # xmm0 = ...
    subsd   %xmm3, %xmm0           # xmm0 = E
    movsd   %xmm0, 80(%rsp)        # Store E

    # === UPDATE s[i] ===
    # New density = max(M, smalldens)
    # M is at [rsp+48]
    movsd   48(%rsp), %xmm0        # xmm0 = M
    cmpsd   24(%rsp), %xmm0        # Compare M with smalldens
    pminsd  24(%rsp), %xmm0        # xmm0 = new_rho (M or smalldens)
    movsd   %xmm0, (%r14,%rbx)     # Store new_rho at s[i]

    # New velocities = momentum / new_rho
    # X is at [rsp+56], Y at [rsp+64], Z at [rsp+72]
    movsd   56(%rsp), %xmm1        # xmm1 = X
    divsd   %xmm0, %xmm1           # xmm1 = X / new_rho
    movsd   %xmm1, 8(%r14,%rbx)    # Store new_u

    movsd   64(%rsp), %xmm2        # xmm2 = Y
    divsd   %xmm0, %xmm2           # xmm2 = Y / new_rho
    movsd   %xmm2, 16(%r14,%rbx)   # Store new_v

    movsd   72(%rsp), %xmm3        # xmm3 = Z
    divsd   %xmm0, %xmm3           # xmm3 = Z / new_rho
    movsd   %xmm3, 24(%r14,%rbx)   # Store new_w

    # New total energy per mass = E / new_rho, but at least smalle
    # E is at [rsp+80]
    movsd   80(%rsp), %xmm4        # xmm4 = E
    divsd   %xmm0, %xmm4           # xmm4 = E / new_rho
    cmpsd   32(%rsp), %xmm4        # Compare with smalle
    pmaxsd  32(%rsp), %xmm4        # xmm4 = new_e (max(E/rho, smalle))
    movsd   %xmm4, 32(%r14,%rbx)   # Store new_e

    # New internal energy = new_e - 0.5 * (u^2 + v^2 + w^2), but at least smalle
    # We have u, v, w in memory at s[i], s[i]+8, s[i]+16.
    # Or we can use the computed xmm1, xmm2, xmm3 (but they are clobbered? No, they are still in xmm1, xmm2, xmm3 from the division).
    # Wait, xmm0 is new_rho. xmm1, xmm2, xmm3 are the new velocities.
    # Let's re-verify:
    # xmm0 = new_rho
    # xmm1 = new_u
    # xmm2 = new_v
    # xmm3 = new_w
    # We need 0.5 * (u^2 + v^2 + w^2)
    # 0.5 is in xmm7.

    mulpd   %xmm1, %xmm1           # This is SSE2, multiplies both elements. We only care about low.
    # Actually, subsd/mulpd operate on low 64 bits for scalar instructions.
    # mulpd is packed. mulsd is scalar.
    # Let's use mulsd to be safe.
    mulsd   %xmm1, %xmm1           # xmm1 = u^2
    mulsd   %xmm2, %xmm2           # xmm2 = v^2
    mulsd   %xmm3, %xmm3           # xmm3 = w^2

    addsd   %xmm2, %xmm1           # xmm1 = u^2 + v^2
    addsd   %xmm3, %xmm1           # xmm1 = u^2 + v^2 + w^2
    mulsd   %xmm7, %xmm1           # xmm1 = 0.5 * (u^2+v^2+w^2)

    # new_ie = new_e - 0.5*speed^2
    # new_e is in xmm4.
    subsd   %xmm1, %xmm4           # xmm4 = new_e - 0.5*speed^2

    # Clamp to smalle
    cmpsd   32(%rsp), %xmm4
    pmaxsd  32(%rsp), %xmm4        # xmm4 = new_ie
    movsd   %xmm4, 40(%r14,%rbx)  # Store new_ie

    addq    $1, %rax
    jmp     .Lloop

.Ldone:
    addq    $56, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
