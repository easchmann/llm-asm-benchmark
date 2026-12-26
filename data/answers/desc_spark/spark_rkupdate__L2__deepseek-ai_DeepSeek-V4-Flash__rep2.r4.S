.text
.globl spark_rkupdate
spark_rkupdate:
    # rdi: n, rsi: s0, rdx: s, rcx: flux
    # xmm0: dt, xmm1: dx, xmm2: c1, xmm3: c2, xmm4: c3
    # xmm5: smalldens, xmm6: smalle

    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    # Move arguments to callee-saved registers
    mov %rdi, %rbx          # n
    mov %rsi, %r12          # s0
    mov %rdx, %r13          # s
    mov %rcx, %r14          # flux

    # Save constants on stack
    sub $64, %rsp
    movsd %xmm0, (%rsp)     # dt
    movsd %xmm1, 8(%rsp)    # dx
    movsd %xmm2, 16(%rsp)   # c1
    movsd %xmm3, 24(%rsp)   # c2
    movsd %xmm4, 32(%rsp)   # c3
    movsd %xmm5, 40(%rsp)   # smalldens
    movsd %xmm6, 48(%rsp)   # smalle

    # Compute theta = c3 * dt
    movsd 32(%rsp), %xmm0
    mulsd (%rsp), %xmm0
    movsd %xmm0, 56(%rsp)   # theta

    # Compute inv_dx = 1.0 / dx
    movsd .L_one(%rip), %xmm0
    divsd 8(%rsp), %xmm0
    movsd %xmm0, 8(%rsp)    # overwrite dx with inv_dx

    # Main loop
    xor %r15, %r15          # i = 0

.L_loop:
    cmp %rbx, %r15
    jge .L_done

    # Compute addresses
    mov %r15, %rax
    imul $48, %rax, %rax
    lea (%r12,%rax), %r8    # s0 + 48*i
    lea (%r13,%rax), %r9    # s + 48*i

    mov %r15, %rax
    imul $40, %rax, %rax
    lea (%r14,%rax), %r10   # flux + 40*i  (face i, left face)
    lea 40(%r10), %r11      # flux + 40*(i+1) (face i+1, right face)

    # ===== Load and process U0 (from s0) =====
    movsd (%r8), %xmm0      # rho0
    movsd 8(%r8), %xmm1     # vx0
    movsd 16(%r8), %xmm2    # vy0
    movsd 24(%r8), %xmm3    # vz0
    movsd 32(%r8), %xmm4    # q0 (total energy per mass)

    # Conservative U0: rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0
    mulsd %xmm0, %xmm1
    mulsd %xmm0, %xmm2
    mulsd %xmm0, %xmm3
    mulsd %xmm0, %xmm4

    # Save U0 conservative values
    movsd %xmm0, 64(%rsp)   # rho0
    movsd %xmm1, 72(%rsp)   # mom_x0
    movsd %xmm2, 80(%rsp)   # mom_y0
    movsd %xmm3, 88(%rsp)   # mom_z0
    movsd %xmm4, 96(%rsp)   # E0

    # ===== Load and process Us (from s) - note: don't read internal energy =====
    movsd (%r9), %xmm0      # rho_s
    movsd 8(%r9), %xmm1     # vx_s
    movsd 16(%r9), %xmm2    # vy_s
    movsd 24(%r9), %xmm3    # vz_s
    movsd 32(%r9), %xmm4    # q_s (total energy per mass)

    # Conservative Us: rho_s, rho_s*vx_s, rho_s*vy_s, rho_s*vz_s, rho_s*q_s
    mulsd %xmm0, %xmm1
    mulsd %xmm0, %xmm2
    mulsd %xmm0, %xmm3
    mulsd %xmm0, %xmm4

    # Save Us conservative values
    movsd %xmm0, 104(%rsp)  # rho_s
    movsd %xmm1, 112(%rsp)  # mom_xs
    movsd %xmm2, 120(%rsp)  # mom_ys
    movsd %xmm3, 128(%rsp)  # mom_zs
    movsd %xmm4, 136(%rsp)  # Es

    # ===== Compute flux differences =====
    # DF_rho = (F_face_right[0] - F_face_left[0]) * inv_dx
    sub $8, %rsp
    movsd (%r10), %xmm0
    movsd (%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd 8(%rsp), %xmm1    # inv_dx (offset affected by sub)
    movsd %xmm1, 144(%rsp)  # DF_rho

    movsd 8(%r10), %xmm0
    movsd 8(%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 152(%rsp)  # DF_mom_x

    movsd 16(%r10), %xmm0
    movsd 16(%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 160(%rsp)  # DF_mom_y

    movsd 24(%r10), %xmm0
    movsd 24(%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 168(%rsp)  # DF_mom_z

    movsd 32(%r10), %xmm0
    movsd 32(%r11), %xmm1
    subsd %xmm0, %xmm1
    mulsd 8(%rsp), %xmm1
    movsd %xmm1, 176(%rsp)  # DF_E
    add $8, %rsp

    # ===== Now compute U_tilde = c1*U0 + c2*Us - theta*DF =====
    # rho_tilde
    movsd 16(%rsp), %xmm0   # c1
    movsd 64(%rsp), %xmm1   # rho0
    mulsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0   # c2
    movsd 104(%rsp), %xmm2  # rho_s
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    movsd 56(%rsp), %xmm0   # theta
    movsd 144(%rsp), %xmm1  # DF_rho
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2      # rho_tilde

    # mom_x_tilde
    movsd 16(%rsp), %xmm0   # c1
    movsd 72(%rsp), %xmm1   # mom_x0
    mulsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0   # c2
    movsd 112(%rsp), %xmm2  # mom_xs
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    movsd 56(%rsp), %xmm0   # theta
    movsd 152(%rsp), %xmm1  # DF_mom_x
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2      # mom_x_tilde

    # mom_y_tilde
    movsd 16(%rsp), %xmm0   # c1
    movsd 80(%rsp), %xmm1   # mom_y0
    mulsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0   # c2
    movsd 120(%rsp), %xmm2  # mom_ys
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    movsd 56(%rsp), %xmm0   # theta
    movsd 160(%rsp), %xmm1  # DF_mom_y
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2      # mom_y_tilde

    # mom_z_tilde
    movsd 16(%rsp), %xmm0   # c1
    movsd 88(%rsp), %xmm1   # mom_z0
    mulsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0   # c2
    movsd 128(%rsp), %xmm2  # mom_zs
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    movsd 56(%rsp), %xmm0   # theta
    movsd 168(%rsp), %xmm1  # DF_mom_z
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2      # mom_z_tilde

    # E_tilde
    movsd 16(%rsp), %xmm0   # c1
    movsd 96(%rsp), %xmm1   # E0
    mulsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0   # c2
    movsd 136(%rsp), %xmm2  # Es
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    movsd 56(%rsp), %xmm0   # theta
    movsd 176(%rsp), %xmm1  # DF_E
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2      # E_tilde

    # ===== Now apply the floors and compute final values =====
    # rho+ = max(rho_tilde, smalldens)
    movsd 40(%rsp), %xmm0   # smalldens
    maxsd %xmm0, %xmm2      # rho_final (stored in xmm2)

    # u+ = mom_tilde / rho+
    # Copy rho_final to xmm0
    movsd %xmm2, %xmm0

    # vx+ = mom_x_tilde / rho+
    movsd %xmm2, %xmm1
    # We need to save mom_x_tilde, mom_y_tilde, mom_z_tilde, E_tilde first
    # They're in xmm2, xmm4, xmm6, xmm8 currently (from the operations above)
    # But we've overwritten some. Let me just reload from the stack.

    # Actually, I need to be more careful. Let me trace through what's in which register:
    # After the tilde computations:
    # xmm2 = rho_tilde
    # xmm4 = mom_x_tilde (actually wait, I'm not sure)
    
    # This is getting confusing. Let me redo this more carefully with explicit loads.

    # Save tilde values
    # Actually, let me just compute everything inline here.

    # rho+ = max(rho_tilde, smalldens)
    movsd 40(%rsp), %xmm0
    movsd %xmm2, %xmm3      # rho_tilde (backup)
    maxsd %xmm0, %xmm3      # rho_final in xmm3

    # vx+ = mom_x_tilde / rho+
    # Need mom_x_tilde - reload from computation
    movsd 16(%rsp), %xmm0   # c1
    movsd 72(%rsp), %xmm1   # mom_x0
    mulsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0   # c2
    movsd 112(%rsp), %xmm2  # mom_xs
    mulsd %xmm0, %xmm2
    addsd %xmm1, %xmm2
    movsd 56(%rsp), %xmm0   # theta
    movsd 152(%rsp), %xmm1  # DF_mom_x
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm2      # mom_x_tilde

    divsd %xmm3, %xmm2      # vx_final

    # vy+ = mom_y_tilde / rho+
    movsd 16(%rsp), %xmm0   # c1
    movsd 80(%rsp), %xmm1   # mom_y0
    mulsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0   # c2
    movsd 120(%rsp), %xmm4  # mom_ys
    mulsd %xmm0, %xmm4
    addsd %xmm1, %xmm4
    movsd 56(%rsp), %xmm0   # theta
    movsd 160(%rsp), %xmm1  # DF_mom_y
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm4      # mom_y_tilde

    divsd %xmm3, %xmm4      # vy_final

    # vz+ = mom_z_tilde / rho+
    movsd 16(%rsp), %xmm0   # c1
    movsd 88(%rsp), %xmm1   # mom_z0
    mulsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0   # c2
    movsd 128(%rsp), %xmm5  # mom_zs
    mulsd %xmm0, %xmm5
    addsd %xmm1, %xmm5
    movsd 56(%rsp), %xmm0   # theta
    movsd 168(%rsp), %xmm1  # DF_mom_z
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm5      # mom_z_tilde

    divsd %xmm3, %xmm5      # vz_final

    # q+ = max(e_min, E_tilde / rho+)
    movsd 16(%rsp), %xmm0   # c1
    movsd 96(%rsp), %xmm1   # E0
    mulsd %xmm0, %xmm1
    movsd 24(%rsp), %xmm0   # c2
    movsd 136(%rsp), %xmm6  # Es
    mulsd %xmm0, %xmm6
    addsd %xmm1, %xmm6
    movsd 56(%rsp), %xmm0   # theta
    movsd 176(%rsp), %xmm1  # DF_E
    mulsd %xmm0, %xmm1
    subsd %xmm1, %xmm6      # E_tilde

    divsd %xmm3, %xmm6      # E_tilde/rho+
    movsd 48(%rsp), %xmm0   # smalle
    maxsd %xmm0, %xmm6      # q_final

    # k+ = 0.5 * (vx+^2 + vy+^2 + vz+^2)
    movsd %xmm2, %xmm7
    mulsd %xmm2, %xmm7      # vx^2
    movsd %xmm4, %xmm8
    mulsd %xmm4, %xmm8      # vy^2
    addsd %xmm7, %xmm8
    movsd %xmm5, %xmm7
    mulsd %xmm5, %xmm7      # vz^2
    addsd %xmm8, %xmm7
    movsd .L_half(%rip), %xmm0
    mulsd %xmm0, %xmm7      # k+

    # e+ = max(e_min, q+ - k+)
    movsd %xmm6, %xmm8
    subsd %xmm7, %xmm8
    movsd 48(%rsp), %xmm0   # smalle
    maxsd %xmm0, %xmm8      # e_final

    # Store results to s[i]
    movsd %xmm3, (%r9)      # rho+
    movsd %xmm2, 8(%r9)     # vx+
    movsd %xmm4, 16(%r9)    # vy+
    movsd %xmm5, 24(%r9)    # vz+
    movsd %xmm6, 32(%r9)    # q+

    inc %r15
    jmp .L_loop

.L_done:
    add $64, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
.L_one:
    .double 1.0
.L_half:
    .double 0.5
