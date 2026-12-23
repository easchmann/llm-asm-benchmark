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
    pushq   %r10
    pushq   %r9
    subq    $64, %rsp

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
    movsd   %xmm0, %xmm7            # xmm7 = dt
    divsd   %xmm1, %xmm7            # xmm7 = dt/dx
    mulsd   %xmm4, %xmm7            # xmm7 = c3*dt/dx
    movsd   %xmm7, 40(%rsp)         # [rsp+40] = factor

    # Save pointers and n
    movq    %rdi, %r12              # r12 = n
    movq    %rsi, %r13              # r13 = s0
    movq    %rdx, %r14              # r14 = s
    movq    %rcx, %r15              # r15 = flux

    # Store 0.5 constant at [rsp+48]
    # 0.5 in double precision: 0x3FE0000000000000
    # Little endian: lower 32 bits first (0x00000000), then upper (0x3FE00000)
    movl    $0x00000000, 48(%rsp)   # lower 32 bits
    movl    $0x3FE00000, 52(%rsp)   # upper 32 bits

    # Initialize loop counter
    xorq    %rax, %rax              # rax = 0

.Lloop:
    cmpq    %r12, %rax
    jge     .Ldone

    movq    %rax, %rbx
    imulq   $48, %rbx              # rbx = i * 48 (byte offset for s0 and s)
    movq    %rax, %r11
    imulq   $40, %r11              # r11 = i * 40 (byte offset for flux, face i)

    # --- MASS ---
    movsd   (%r13,%rbx), %xmm0     # xmm0 = rho0
    movsd   (%r14,%rbx), %xmm1     # xmm1 = rho (current density in s)
    movsd   (%r15,%r11), %xmm2     # xmm2 = flux_m_left  (face i, component 0)
    movsd   40(%r15,%r11), %xmm3   # xmm3 = flux_m_right (face i+1, component 0)
    subsd   %xmm2, %xmm3           # xmm3 = flux_m_right - flux_m_left
    mulsd   40(%rsp), %xmm3        # xmm3 = factor * (flux_m_r - flux_m_l)
    mulsd   (%rsp), %xmm0          # xmm0 = c1 * rho0
    mulsd   8(%rsp), %xmm1         # xmm1 = c2 * rho
    addsd   %xmm1, %xmm0           # xmm0 = c1*rho0 + c2*rho
    subsd   %xmm3, %xmm0           # xmm0 = M (mass)
    movsd   %xmm0, 56(%rsp)        # Store M temporarily

    # --- X-MOMENTUM ---
    movsd   (%r13,%rbx), %xmm0     # xmm0 = rho0
    mulsd   8(%r13,%rbx), %xmm0    # xmm0 = rho0 * u0
    movsd   (%r14,%rbx), %xmm1     # xmm1 = rho
    mulsd   8(%r14,%rbx), %xmm1    # xmm1 = rho * u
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
    movsd   (%r13,%rbx), %xmm0     # xmm0 = rho0
    mulsd   16(%r13,%rbx), %xmm0   # xmm0 = rho0 * v0
    movsd   (%r14,%rbx), %xmm1     # xmm1 = rho
    mulsd   16(%r14,%rbx), %xmm1   # xmm1 = rho * v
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
    movsd   (%r13,%rbx), %xmm0     # xmm0 = rho0
    mulsd   24(%r13,%rbx), %xmm0   # xmm0 = rho0 * w0
    movsd   (%r14,%rbx), %xmm1     # xmm1 = rho
    mulsd   24(%r14,%rbx), %xmm1   # xmm1 = rho * w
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
    movsd   (%r13,%rbx), %xmm0     # xmm0 = rho0
    mulsd   32(%r13,%rbx), %xmm0   # xmm0 = rho0 * e0
    movsd   (%r14,%rbx), %xmm1     # xmm1 = rho
    mulsd   32(%r14,%rbx), %xmm1   # xmm1 = rho * e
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
    movsd   56(%rsp), %xmm0        # xmm0 = M
    movsd   24(%rsp), %xmm1        # xmm1 = smalldens
    pminsd  %xmm1, %xmm0           # xmm0 = max(M, smalldens) = new_rho
    movsd   %xmm0, (%r14,%rbx)     # Store new_rho at s[i]

    # New velocities = momentum / new_rho
    movsd   64(%rsp), %xmm1        # xmm1 = X
    divsd   %xmm0, %xmm1           # xmm1 = X / new_rho = new_u
    movsd   %xmm1, 8(%r14,%rbx)    # Store new_u

    movsd   72(%rsp), %xmm2        # xmm2 = Y
    divsd   %xmm0, %xmm2           # xmm2 = Y / new_rho = new_v
    movsd   %xmm2, 16(%r14,%rbx)   # Store new_v

    movsd   80(%rsp), %xmm3        # xmm3 = Z
    divsd   %xmm0, %xmm3           # xmm3 = Z / new_rho = new_w
    movsd   %xmm3, 24(%r14,%rbx)   # Store new_w

    # New total energy per mass = E / new_rho, but at least smalle
    movsd   88(%rsp), %xmm4        # xmm4 = E
    divsd   %xmm0, %xmm4           # xmm4 = E / new_rho
    movsd   32(%rsp), %xmm1        # xmm1 = smalle
    pmaxsd  %xmm1, %xmm4           # xmm4 = max(E/rho, smalle) = new_e
    movsd   %xmm4, 32(%r14,%rbx)   # Store new_e

    # New internal energy = new_e - 0.5 * (u^2 + v^2 + w^2), but at least smalle
    movsd   8(%r14,%rbx), %xmm1    # xmm1 = new_u
    movsd   16(%r14,%rbx), %xmm2   # xmm2 = new_v
    movsd   24(%r14,%rbx), %xmm3   # xmm3 = new_w

    mulsd   %xmm1, %xmm1           # xmm1 = u^2
    mulsd   %xmm2, %xmm2           # xmm2 = v^2
    mulsd   %xmm3, %xmm3           # xmm3 = w^2

    addsd   %xmm2, %xmm1           # xmm1 = u^2 + v^2
    addsd   %xmm3, %xmm1           # xmm1 = u^2 + v^2 + w^2

    movsd   48(%rsp), %xmm2        # xmm2 = 0.5
    mulsd   %xmm2, %xmm1           # xmm1 = 0.5 * (u^2+v^2+w^2)

    subsd   %xmm1, %xmm4           # xmm4 = new_e - 0.5*speed^2

    # Clamp to smalle
    movsd   32(%rsp), %xmm1        # xmm1 = smalle
    pmaxsd  %xmm1, %xmm4           # xmm4 = new_ie
    movsd   %xmm4, 40(%r14,%rbx)   # Store new_ie

    addq    $1, %rax
    jmp     .Lloop

.Ldone:
    addq    $64, %rsp
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   spark_rkupdate, .-spark_rkupdate
    .section .note.GNU-stack,"",@progbits
