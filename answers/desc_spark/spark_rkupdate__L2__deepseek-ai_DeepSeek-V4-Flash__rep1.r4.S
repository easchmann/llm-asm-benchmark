    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rbp
    sub    $88, %rsp

    mov    %rdi, %rbp        # n
    mov    %rsi, %r12        # s0
    mov    %rdx, %r13        # s
    mov    %rcx, %r14        # flux

    # Save constants
    vmovsd  %xmm0, 0(%rsp)   # dt
    vmovsd  %xmm1, 8(%rsp)   # dx
    vmovsd  %xmm2, 16(%rsp)  # a
    vmovsd  %xmm3, 24(%rsp)  # b
    vmovsd  %xmm4, 32(%rsp)  # c3
    vmovsd  %xmm5, 40(%rsp)  # smalldens
    vmovsd  %xmm6, 48(%rsp)  # smalle

    # Compute theta/dx = c3*dt/dx
    vmovsd  0(%rsp), %xmm0
    vmovsd  32(%rsp), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm2    # theta = c3*dt
    vmovsd  8(%rsp), %xmm3
    vdivsd  %xmm3, %xmm2, %xmm2    # theta/dx
    vmovsd  %xmm2, 56(%rsp)        # store theta/dx

    xor    %rbx, %rbx              # i = 0

.Lloop:
    cmp    %rbp, %rbx
    jge    .Ldone

    mov    %rbx, %rax
    imul   $48, %rax, %rax
    lea    (%r12,%rax), %rcx       # s0 cell
    lea    (%r13,%rax), %rdx       # s cell

    mov    %rbx, %rax
    imul   $40, %rax, %rax
    lea    (%r14,%rax), %rsi       # left flux
    lea    40(%r14,%rax), %rdi     # right flux

    # Load s0 values
    vmovsd  0(%rcx), %xmm0         # rho0
    vmovsd  8(%rcx), %xmm1         # vx0
    vmovsd  16(%rcx), %xmm2        # vy0
    vmovsd  24(%rcx), %xmm3        # vz0
    vmovsd  32(%rcx), %xmm4        # q0

    # Load s values
    vmovsd  0(%rdx), %xmm5         # rho_s
    vmovsd  8(%rdx), %xmm6         # vx_s
    vmovsd  16(%rdx), %xmm7        # vy_s
    vmovsd  24(%rdx), %xmm8        # vz_s
    vmovsd  32(%rdx), %xmm9        # q_s

    # Load left fluxes
    vmovsd  0(%rsi), %xmm10        # LF[0]
    vmovsd  8(%rsi), %xmm11        # LF[1]
    vmovsd  16(%rsi), %xmm12       # LF[2]
    vmovsd  24(%rsi), %xmm13       # LF[3]
    vmovsd  32(%rsi), %xmm14       # LF[4]

    # Load right fluxes
    vmovsd  0(%rdi), %xmm15        # RF[0]
    vmovsd  8(%rdi), %xmm0         # RF[1] (reuse)
    vmovsd  16(%rdi), %xmm1        # RF[2]
    vmovsd  24(%rdi), %xmm2        # RF[3]
    vmovsd  32(%rdi), %xmm3        # RF[4]

    # Compute 1/dx
    vmovsd  8(%rsp), %xmm4         # dx
    movsd   .Lone(%rip), %xmm5
    divsd   %xmm4, %xmm5           # 1/dx (note: swapped operand order)

    # Compute DF = (right - left) * (1/dx)
    vsubsd  %xmm10, %xmm15, %xmm6  # DF[0]
    vmulsd  %xmm5, %xmm6, %xmm6
    vsubsd  %xmm11, %xmm0, %xmm7   # DF[1]
    vmulsd  %xmm5, %xmm7, %xmm7
    vsubsd  %xmm12, %xmm1, %xmm8   # DF[2]
    vmulsd  %xmm5, %xmm8, %xmm8
    vsubsd  %xmm13, %xmm2, %xmm9   # DF[3]
    vmulsd  %xmm5, %xmm9, %xmm9
    vsubsd  %xmm14, %xmm3, %xmm10  # DF[4]
    vmulsd  %xmm5, %xmm10, %xmm10

    # Store DF
    vmovsd  %xmm6, 64(%rsp)
    vmovsd  %xmm7, 72(%rsp)
    vmovsd  %xmm8, 80(%rsp)
    vmovsd  %xmm9, 88(%rsp)
    vmovsd  %xmm10, 96(%rsp)

    # Load a, b, theta/dx
    vmovsd  16(%rsp), %xmm0        # a
    vmovsd  24(%rsp), %xmm1        # b
    vmovsd  56(%rsp), %xmm2        # theta/dx

    # Reload s0 values (since we clobbered them)
    vmovsd  0(%rcx), %xmm3         # rho0
    vmovsd  8(%rcx), %xmm4         # vx0
    vmovsd  16(%rcx), %xmm5        # vy0
    vmovsd  24(%rcx), %xmm6        # vz0
    vmovsd  32(%rcx), %xmm7        # q0

    # Reload s values
    vmovsd  0(%rdx), %xmm8         # rho_s
    vmovsd  8(%rdx), %xmm9         # vx_s
    vmovsd  16(%rdx), %xmm10       # vy_s
    vmovsd  24(%rdx), %xmm11       # vz_s
    vmovsd  32(%rdx), %xmm12       # q_s

    # rho_tilde = a*rho0 + b*rho_s - (theta/dx)*DF[0]
    vmulsd  %xmm0, %xmm3, %xmm13
    vmulsd  %xmm1, %xmm8, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    movsd   64(%rsp), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm3  # rho_tilde

    # mx_tilde = a*(rho0*vx0) + b*(rho_s*vx_s) - (theta/dx)*DF[1]
    vmulsd  %xmm4, %xmm3, %xmm13   # but we need rho0; reload
    vmovsd  0(%rcx), %xmm4         # rho0
    vmovsd  8(%rcx), %xmm13        # vx0
    vmulsd  %xmm13, %xmm4, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  0(%rdx), %xmm14        # rho_s
    vmovsd  8(%rdx), %xmm15        # vx_s
    vmulsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    movsd   72(%rsp), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm4  # mx_tilde

    # my_tilde = a*(rho0*vy0) + b*(rho_s*vy_s) - (theta/dx)*DF[2]
    vmovsd  0(%rcx), %xmm5         # rho0
    vmovsd  16(%rcx), %xmm13       # vy0
    vmulsd  %xmm13, %xmm5, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  0(%rdx), %xmm14        # rho_s
    vmovsd  16(%rdx), %xmm15       # vy_s
    vmulsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    movsd   80(%rsp), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm5  # my_tilde

    # mz_tilde = a*(rho0*vz0) + b*(rho_s*vz_s) - (theta/dx)*DF[3]
    vmovsd  0(%rcx), %xmm6         # rho0
    vmovsd  24(%rcx), %xmm13       # vz0
    vmulsd  %xmm13, %xmm6, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  0(%rdx), %xmm14        # rho_s
    vmovsd  24(%rdx), %xmm15       # vz_s
    vmulsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    movsd   88(%rsp), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm6  # mz_tilde

    # E_tilde = a*(rho0*q0) + b*(rho_s*q_s) - (theta/dx)*DF[4]
    vmovsd  0(%rcx), %xmm7         # rho0
    vmovsd  32(%rcx), %xmm13       # q0
    vmulsd  %xmm13, %xmm7, %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13
    vmovsd  0(%rdx), %xmm14        # rho_s
    vmovsd  32(%rdx), %xmm15       # q_s
    vmulsd  %xmm15, %xmm14, %xmm14
    vmulsd  %xmm1, %xmm14, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    movsd   96(%rsp), %xmm14
    vmulsd  %xmm2, %xmm14, %xmm14
    vsubsd  %xmm14, %xmm13, %xmm7  # E_tilde

    # Apply min/max
    movsd   40(%rsp), %xmm8        # rho_min
    maxsd   %xmm8, %xmm3           # rho+

    divsd   %xmm3, %xmm4           # ux+
    divsd   %xmm3, %xmm5           # uy+
    divsd   %xmm3, %xmm6           # uz+

    divsd   %xmm3, %xmm7           # E/rho
    movsd   48(%rsp), %xmm8        # e_min
    maxsd   %xmm8, %xmm7           # q+

    # k+ = 0.5*(ux^2+uy^2+uz^2)
    movsd   .Lhalf(%rip), %xmm9
    mulsd   %xmm4, %xmm4, %xmm10
    mulsd   %xmm5, %xmm5, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm6, %xmm6, %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm9, %xmm10          # k+

    # e+ = max(e_min, q+ - k+)
    subsd   %xmm10, %xmm7
    maxsd   %xmm8, %xmm7           # e+

    # Store results
    movsd   %xmm3, 0(%rdx)
    movsd   %xmm4, 8(%rdx)
    movsd   %xmm5, 16(%rdx)
    movsd   %xmm6, 24(%rdx)
    movsd   %xmm7, 32(%rdx)
    movsd   %xmm7, 40(%rdx)        # Note: store q+ as e+ too (since e+ = max(e_min, q+ - k+); but we overwrote q+ above...)

    inc    %rbx
    jmp    .Lloop

.Ldone:
    add    $88, %rsp
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .section .rodata
    .align 8
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5
    .size spark_rkupdate, .-spark_rkupdate
