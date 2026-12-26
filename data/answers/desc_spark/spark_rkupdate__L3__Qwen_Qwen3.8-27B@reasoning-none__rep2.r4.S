    .text
    .globl spark_rkupdate
    .p2align 4
    .type   spark_rkupdate, @function

spark_rkupdate:
    # System V AMD64 calling convention:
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

    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    subq    $64, %rsp

    # Save XMM registers (XMM0-XMM7 are caller-saved, but we'll use them)
    # We need to compute factor = c3 * dt / dx
    # Let's use stack for constants to keep them available

    # Store constants on stack
    # [rsp+0]  = c1
    # [rsp+8]  = c2
    # [rsp+16] = c3 (not needed after factor computed)
    # [rsp+24] = smalldens
    # [rsp+32] = smalle
    # [rsp+40] = factor
    # [rsp+48] = 0.5 (constant)

    movsd   %xmm2, (%rsp)           # c1
    movsd   %xmm3, 8(%rsp)          # c2
    movsd   %xmm5, 24(%rsp)         # smalldens
    movsd   %xmm6, 32(%rsp)         # smalle

    # Compute factor = c3 * dt / dx
    # %xmm4 = c3, %xmm0 = dt, %xmm1 = dx
    movsd   %xmm0, %xmm7            # xmm7 = dt
    divsd   %xmm1, %xmm7            # xmm7 = dt / dx
    mulsd   %xmm4, %xmm7            # xmm7 = c3 * dt / dx = factor
    movsd   %xmm7, 40(%rsp)         # [rsp+40] = factor

    # Store 0.5 constant
    # 0.5 in IEEE 754 double: 0x3FE0000000000000
    # Little endian: 0x00000000 0x3FE00000
    movl    $0x00000000, 48(%rsp)
    movl    $0x3FE00000, 52(%rsp)

    # Save pointers
    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = s0
    movq    %rdx, %r14              # r14 = s
    movq    %rcx, %r15              # r15 = flux

    # Initialize loop counter
    xorq    %rax, %rax              # rax = 0

.Lloop:
    cmpq    %r12, %rax
    jge     .Ldone

    # Compute offsets
    # rbx = i * 48 (byte offset into s0 and s for cell i)
    movq    %rax, %rbx
    imulq   $48, %rbx               # rbx = i * 48

    # r11 = i * 40 (byte offset for flux face i)
    movq    %rax, %r11
    imulq   $40, %r11               # r11 = i * 40

    # ============ COMPUTE CONSERVED QUANTITIES ============

    # --- MASS (component 0) ---
    # M = c1 * rho0 + c2 * rho - factor * (flux_m[i+1] - flux_m[i])
    # rho0 = s0[6*i+0] = s0[i*48 + 0]
    # rho  = s[6*i+0]   = s[i*48 + 0]
    # flux_m[i]   = flux[5*i + 0]   = flux[i*40 + 0]
    # flux_m[i+1] = flux[5*(i+1)+0] = flux[i*40 + 40]

    movsd   (%r13,%rbx), %xmm0      # xmm0 = rho0
    movsd   (%r14,%rbx), %xmm1      # xmm1 = rho
    movsd   (%r15,%r11), %xmm2      # xmm2 = flux_m_left  (face i, comp 0)
    movsd   40(%r15,%r11), %xmm3    # xmm3 = flux_m_right (face i+1, comp 0)
    subsd   %xmm2, %xmm3            # xmm3 = flux_m_right - flux_m_left
    mulsd   40(%rsp), %xmm3         # xmm3 = factor * (flux_m_r - flux_m_l)
    mulsd   (%rsp), %xmm0           # xmm0 = c1 * rho0
    mulsd   8(%rsp), %xmm1          # xmm1 = c2 * rho
    addsd   %xmm1, %xmm0            # xmm0 = c1*rho0 + c2*rho
    subsd   %xmm3, %xmm0            # xmm0 = M
    movsd   %xmm0, 56(%rsp)         # Store M at [rsp+56]

    # --- X-MOMENTUM (component 1) ---
    # X = c1 * (rho0*u0) + c2 * (rho*u) - factor * (flux_mx[i+1] - flux_mx[i])
    # u0 = s0[6*i+1] = s0[i*48 + 8]
    # u  = s[6*i+1]   = s[i*48 + 8]
    # flux_mx[i]   = flux[5*i + 1]   = flux[i*40 + 8]
    # flux_mx[i+1] = flux[5*(i+1)+1] = flux[i*40 + 48]

    movsd   (%r13,%rbx), %xmm0      # xmm0 = rho0
    mulsd   8(%r13,%rbx), %xmm0     # xmm0 = rho0 * u0
    movsd   (%r14,%rbx), %xmm1      # xmm1 = rho
    mulsd   8(%r14,%rbx), %xmm1     # xmm1 = rho * u
    movsd   8(%r15,%r11), %xmm2     # xmm2 = flux_mx_left
    movsd   48(%r15,%r11), %xmm3    # xmm3 = flux_mx_right
    subsd   %xmm2, %xmm3            # xmm3 = flux_mx_r - flux_mx_l
    mulsd   40(%rsp), %xmm3         # xmm3 = factor * (...)
    mulsd   (%rsp), %xmm0           # xmm0 = c1 * (rho0*u0)
    mulsd   8(%rsp), %xmm1          # xmm1 = c2 * (rho*u)
    addsd   %xmm1, %xmm0            # xmm0 = c1*(rho0*u0) + c2*(rho*u)
    subsd   %xmm3, %xmm0            # xmm0 = X
    movsd   %xmm0, 64(%rsp)         # Store X at [rsp+64]

    # --- Y-MOMENTUM (component 2) ---
    # Y = c1 * (rho0*v0) + c2 * (rho*v) - factor * (flux_my[i+1] - flux_my[i])
    # v0 = s0[6*i+2] = s0[i*48 + 16]
    # v  = s[6*i+2]   = s[i*48 + 16]
    # flux_my[i]   = flux[5*i + 2]   = flux[i*40 + 16]
    # flux_my[i+1] = flux[5*(i+1)+2] = flux[i*40 + 56]

    movsd   (%r13,%rbx), %xmm0      # xmm0 = rho0
    mulsd   16(%r13,%rbx), %xmm0    # xmm0 = rho0 * v0
    movsd   (%r14,%rbx), %xmm1      # xmm1 = rho
    mulsd   16(%r14,%rbx), %xmm1    # xmm1 = rho * v
    movsd   16(%r15,%r11), %xmm2    # xmm2 = flux_my_left
    movsd   56(%r15,%r11), %xmm3    # xmm3 = flux_my_right
    subsd   %xmm2, %xmm3            # xmm3 = flux_my_r - flux_my_l
    mulsd   40(%rsp), %xmm3         # xmm3 = factor * (...)
    mulsd   (%rsp), %xmm0           # xmm0 = c1 * (rho0*v0)
    mulsd   8(%rsp), %xmm1          # xmm1 = c2 * (rho*v)
    addsd   %xmm1, %xmm0            # xmm0 = c1*(rho0*v0) + c2*(rho*v)
    subsd   %xmm3, %xmm0            # xmm0 = Y
    movsd   %xmm0, 72(%rsp)         # Store Y at [rsp+72]

    # --- Z-MOMENTUM (component 3) ---
    # Z = c1 * (rho0*w0) + c2 * (rho*w) - factor * (flux_mz[i+1] - flux_mz[i])
    # w0 = s0[6*i+3] = s0[i*48 + 24]
    # w  = s[6*i+3]   = s[i*48 + 24]
    # flux_mz[i]   = flux[5*i + 3]   = flux[i*40 + 24]
    # flux_mz[i+1] = flux[5*(i+1)+3] = flux[i*40 + 64]

    movsd   (%r13,%rbx), %xmm0      # xmm0 = rho0
    mulsd   24(%r13,%rbx), %xmm0    # xmm0 = rho0 * w0
    movsd   (%r14,%rbx), %xmm1      # xmm1 = rho
    mulsd   24(%r14,%rbx), %xmm1    # xmm1 = rho * w
    movsd   24(%r15,%r11), %xmm2    # xmm2 = flux_mz_left
    movsd   64(%r15,%r11), %xmm3    # xmm3 = flux_mz_right
    subsd   %xmm2, %xmm3            # xmm3 = flux_mz_r - flux_mz_l
    mulsd   40(%rsp), %xmm3         # xmm3 = factor * (...)
    mulsd   (%rsp), %xmm0           # xmm0 = c1 * (rho0*w0)
    mulsd   8(%rsp), %xmm1          # xmm1 = c2 * (rho*w)
    addsd   %xmm1, %xmm0            # xmm0 = c1*(rho0*w0) + c2*(rho*w)
    subsd   %xmm3, %xmm0            # xmm0 = Z
    movsd   %xmm0, 80(%rsp)         # Store Z at [rsp+80]

    # --- ENERGY (component 4) ---
    # E = c1 * (rho0*e0) + c2 * (rho*e) - factor * (flux_e[i+1] - flux_e[i])
    # e0 = s0[6*i+4] = s0[i*48 + 32]
    # e  = s[6*i+4]   = s[i*48 + 32]
    # flux_e[i]   = flux[5*i + 4]   = flux[i*40 + 32]
    # flux_e[i+1] = flux[5*(i+1)+4] = flux[i*40 + 72]

    movsd   (%r13,%rbx), %xmm0      # xmm0 = rho0
    mulsd   32(%r13,%rbx), %xmm0    # xmm0 = rho0 * e0
    movsd   (%r14,%rbx), %xmm1      # xmm1 = rho
    mulsd   32(%r14,%rbx), %xmm1    # xmm1 = rho * e
    movsd   32(%r15,%r11), %xmm2    # xmm2 = flux_e_left
    movsd   72(%r15,%r11), %xmm3    # xmm3 = flux_e_right
    subsd   %xmm2, %xmm3            # xmm3 = flux_e_r - flux_e_l
    mulsd   40(%rsp), %xmm3         # xmm3 = factor * (...)
    mulsd   (%rsp), %xmm0           # xmm0 = c1 * (rho0*e0)
    mulsd   8(%rsp), %xmm1          # xmm1 = c2 * (rho*e)
    addsd   %xmm1, %xmm0            # xmm0 = c1*(rho0*e0) + c2*(rho*e)
    subsd   %xmm3, %xmm0            # xmm0 = E
    movsd   %xmm0, 88(%rsp)         # Store E at [rsp+88]

    # ============ UPDATE s[i] ============

    # New density = max(M, smalldens)
    movsd   56(%rsp), %xmm0         # xmm0 = M
    movsd   24(%rsp), %xmm1         # xmm1 = smalldens
    pminsd  %xmm1, %xmm0            # xmm0 = max(M, smalldens) = new_rho
    movsd   %xmm0, (%r14,%rbx)      # Store new_rho at s[i][0]

    # New x-velocity = X / new_rho
    movsd   64(%rsp), %xmm1         # xmm1 = X
    divsd   %xmm0, %xmm1            # xmm1 = X / new_rho = new_u
    movsd   %xmm1, 8(%r14,%rbx)     # Store new_u at s[i][1]

    # New y-velocity = Y / new_rho
    movsd   72(%rsp), %xmm2         # xmm2 = Y
    divsd   %xmm0, %xmm2            # xmm2 = Y / new_rho = new_v
    movsd   %xmm2, 16(%r14,%rbx)    # Store new_v at s[i][2]

    # New z-velocity = Z / new_rho
    movsd   80(%rsp), %xmm3         # xmm3 = Z
    divsd   %xmm0, %xmm3            # xmm3 = Z / new_rho = new_w
    movsd   %xmm3, 24(%r14,%rbx)    # Store new_w at s[i][3]

    # New total energy per mass = E / new_rho, but at least smalle
    movsd   88(%rsp), %xmm4         # xmm4 = E
    divsd   %xmm0, %xmm4            # xmm4 = E / new_rho
    movsd   32(%rsp), %xmm1         # xmm1 = smalle
    pmaxsd  %xmm1, %xmm4            # xmm4 = max(E/new_rho, smalle) = new_e
    movsd   %xmm4, 32(%r14,%rbx)    # Store new_e at s[i][4]

    # New internal energy = new_e - 0.5 * (u^2 + v^2 + w^2), but at least smalle
    # Load new velocities
    movsd   8(%r14,%rbx), %xmm1     # xmm1 = new_u
    movsd   16(%r14,%rbx), %xmm2    # xmm2 = new_v
    movsd   24(%r14,%rbx), %xmm3    # xmm3 = new_w

    # Compute u^2 + v^2 + w^2
    mulsd   %xmm1, %xmm1            # xmm1 = u^2
    mulsd   %xmm2, %xmm2            # xmm2 = v^2
    mulsd   %xmm3, %xmm3            # xmm3 = w^2
    addsd   %xmm2, %xmm1            # xmm1 = u^2 + v^2
    addsd   %xmm3, %xmm1            # xmm1 = u^2 + v^2 + w^2

    # Multiply by 0.5
    movsd   48(%rsp), %xmm2         # xmm2 = 0.5
    mulsd   %xmm2, %xmm1            # xmm1 = 0.5 * (u^2+v^2+w^2)

    # Subtract from new_e
    subsd   %xmm1, %xmm4            # xmm4 = new_e - 0.5*speed^2

    # Clamp to smalle
    movsd   32(%rsp), %xmm1         # xmm1 = smalle
    pmaxsd  %xmm1, %xmm4            # xmm4 = max(new_e - 0.5*speed^2, smalle) = new_ie
    movsd   %xmm4, 40(%r14,%rbx)    # Store new_ie at s[i][5]

    # Increment loop counter
    addq    $1, %rax
    jmp     .Lloop

.Ldone:
    # Epilogue: restore callee-saved registers
    addq    $64, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
