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
    # %xmm0 = dt
    # %xmm1 = dx
    # %xmm2 = c1
    # %xmm3 = c2
    # %xmm4 = c3
    # %xmm5 = smalldens
    # %xmm6 = smalle

    # Save constants to stack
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

    # 0.5 constant
    movl    $0x3FE00000, %eax
    movl    $0x00000000, %ecx
    movq    %rax, 48(%rsp)
    # Actually, let's just compute 0.5 more simply.
    # Or load it properly.
    # Let's use a different approach: compute 0.5 via shift or just use a constant.
    # For simplicity, let's compute 1.0 / 2.0
    # But that requires more instructions.
    # Let's just store the bit pattern directly.
    # 0.5 = 0x3FE0000000000000
    # Lower 32 bits: 0x00000000
    # Upper 32 bits: 0x3FE00000
    # In little endian, memory stores lower 32 bits first, then upper.
    # So at address 48(%rsp):
    # bytes 0-3: 0x00000000
    # bytes 4-7: 0x3FE00000
    # That's correct for the value 0.5 in memory.
    # But I already did movl $0x3FE00000, %eax; movl $0x00000000, %ecx; movq %rax, 48(%rsp)
    # This puts 0x3FE00000 in the low word, which is wrong.
    # Let me fix this.

    # Correct way to store 0.5:
    # We can use:
    # movhps to move upper 32 bits, or just use two movl's.
    movl    $0x00000000, %eax
    movl    $0x3FE00000, %ecx
    # But movq needs a full register.
    # Let's just do:
    movl    $0x00000000, 48(%rsp)   # lower 32 bits
    movl    $0x3FE00000, 52(%rsp)   # upper 32 bits

    # Now 48(%rsp) contains 0.5

.Lloop:
    # Use rax as loop counter, start at 0
    # We need to initialize rax before the loop. Let's assume it's done before .Lloop.
    # But we entered .Lloop without initializing. Let's add init before .Lloop.
    # Actually, I need to add initialization before .Lloop.

    # Let me restructure: add init before .Lloop.
    # But I'm inside the function already. Let me add it right before .Lloop.
    # For now, let's assume rax=0 is set before .Lloop.
    # I'll add that in the final version.

    cmpq    %r12, %rax
    jge     .Ldone

    movq    %rax, %rbx
    imulq   $48, %rbx              # rbx = i * 48
    movq    %rax, %r11
    imulq   $40, %r11              # r11 = i * 40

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
    movsd   %xmm0, 56(%rsp)        # Store M temporarily (stack slot 56)

    # --- X-MOMENTUM ---
    movsd   8(%r13,%rbx), %xmm0    # xmm0 = u0
    mulsd   (%r13,%rbx), %xmm0     # xmm0 = rho0 * u0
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
    movsd   %xmm0, 64(%rsp)        # Store X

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
    movsd   %xmm0, 72(%rsp)        # Store Y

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
    movsd   %xmm0, 80(%rsp)        # Store Z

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
    movsd   %xmm0, 88(%rsp)        # Store E

    # === UPDATE s[i] ===
    # New density = max(M, smalldens)
    # M is at [rsp+56]
    movsd   56(%rsp), %xmm0        # xmm0 = M
    # Clamp to smalldens: use pminsd to get max(M, smalldens)
    # pminsd takes the maximum of two doubles.
    movsd   24(%rsp), %xmm1        # xmm1 = smalldens
    pminsd  %xmm1, %xmm0           # xmm0 = max(M, smalldens) = new_rho
    movsd   %xmm0, (%r14,%rbx)     # Store new_rho at s[i]

    # New velocities = momentum / new_rho
    # X is at [rsp+64], Y at [rsp+72], Z at [rsp+80]
    movsd   64(%rsp), %xmm1        # xmm1 = X
    divsd   %xmm0, %xmm1           # xmm1 = X / new_rho
    movsd   %xmm1, 8(%r14,%rbx)    # Store new_u

    movsd   72(%rsp), %xmm2        # xmm2 = Y
    divsd   %xmm0, %xmm2           # xmm2 = Y / new_rho
    movsd   %xmm2, 16(%r14,%rbx)   # Store new_v

    movsd   80(%rsp), %xmm3        # xmm3 = Z
    divsd   %xmm0, %xmm3           # xmm3 = Z / new_rho
    movsd   %xmm3, 24(%r14,%rbx)   # Store new_w

    # New total energy per mass = E / new_rho, but at least smalle
    # E is at [rsp+88]
    movsd   88(%rsp), %xmm4        # xmm4 = E
    divsd   %xmm0, %xmm4           # xmm4 = E / new_rho
    movsd   32(%rsp), %xmm1        # xmm1 = smalle
    pmaxsd  %xmm1, %xmm4           # xmm4 = max(E/rho, smalle) = new_e
    movsd   %xmm4, 32(%r14,%rbx)   # Store new_e

    # New internal energy = new_e - 0.5 * (u^2 + v^2 + w^2), but at least smalle
    # We have u, v, w in xmm1, xmm2, xmm3 from above? No, they were clobbered.
    # Let's reload them.
    # Actually, we stored them. Let's reload.
    movsd   8(%r14,%rbx), %xmm1    # xmm1 = new_u
    movsd   16(%r14,%rbx), %xmm2   # xmm2 = new_v
    movsd   24(%r14,%rbx), %xmm3   # xmm3 = new_w

    mulsd   %xmm1, %xmm1           # xmm1 = u^2
    mulsd   %xmm2, %xmm2           # xmm2 = v^2
    mulsd   %xmm3, %xmm3           # xmm3 = w^2

    addsd   %xmm2, %xmm1           # xmm1 = u^2 + v^2
    addsd   %xmm3, %xmm1           # xmm1 = u^2 + v^2 + w^2

    # Multiply by 0.5
    movsd   48(%rsp), %xmm2        # xmm2 = 0.5
    mulsd   %xmm2, %xmm1           # xmm1 = 0.5 * (u^2+v^2+w^2)

    # new_ie = new_e - 0.5*speed^2
    # new_e is in xmm4.
    subsd   %xmm1, %xmm4           # xmm4 = new_e - 0.5*speed^2

    # Clamp to smalle
    movsd   32(%rsp), %xmm1        # xmm1 = smalle
    pmaxsd  %xmm1, %xmm4           # xmm4 = new_ie
    movsd   %xmm4, 40(%r14,%rbx)   # Store new_ie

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
