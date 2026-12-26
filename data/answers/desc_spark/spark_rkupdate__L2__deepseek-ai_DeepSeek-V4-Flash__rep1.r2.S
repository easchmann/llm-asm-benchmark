    .text
    .globl spark_rkupdate
    .type spark_rkupdate, @function

spark_rkupdate:
    # rdi = n, rsi = s0, rdx = s, rcx = flux
    # xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
    # xmm5 = smalldens, xmm6 = smalle

    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rbp
    sub    $64, %rsp          # room for 4 doubles of DF[0..3] and scratch

    mov    %rdi, %rbp        # n
    mov    %rsi, %r12        # s0
    mov    %rdx, %r13        # s
    mov    %rcx, %r14        # flux

    # Compute constants
    vmulpd  %xmm4, %xmm0, %xmm7      # theta = c3*dt
    vmovapd %xmm2, %xmm8             # a = c1
    vmovapd %xmm3, %xmm9             # b = c2
    vmovapd .Lone(%rip), %xmm10
    vdivpd  %xmm1, %xmm10, %xmm10    # 1/dx
    vmulpd  %xmm7, %xmm10, %xmm11    # theta/dx
    vxorpd  %xmm12, %xmm12, %xmm12
    vsubpd  %xmm11, %xmm12, %xmm13   # -theta/dx

    # Broadcast constants (for later use)
    vbroadcastsd %xmm5, %ymm14       # rho_min
    vbroadcastsd %xmm6, %ymm15       # e_min

    xor    %rbx, %rbx                # i = 0

.Lloop:
    cmp    %rbp, %rbx
    jge    .Ldone

    # Cell pointers
    mov    %rbx, %rax
    imul   $48, %rax, %rax
    lea    (%r12,%rax), %rcx          # &s0[6*i]
    lea    (%r13,%rax), %rdx          # &s[6*i]

    # Flux pointers
    mov    %rbx, %rax
    imul   $40, %rax, %rax
    lea    (%r14,%rax), %rsi          # left flux
    lea    40(%r14,%rax), %rdi        # right flux

    # Load s0 and s (first 4 components)
    vmovupd 0(%rcx), %ymm0            # rho0, vx0, vy0, vz0
    vmovupd 0(%rdx), %ymm1            # rho_s, vx_s, vy_s, vz_s

    # Load q0, q_s
    vmovsd  32(%rcx), %xmm2           # q0
    vmovsd  32(%rdx), %xmm3           # q_s

    # Load fluxes (4 doubles each)
    vmovupd 0(%rsi), %ymm4            # left flux [0..3]
    vmovupd 0(%rdi), %ymm5            # right flux [0..3]
    vmovsd  32(%rsi), %xmm6           # left flux [4]
    vmovsd  32(%rdi), %xmm7           # right flux [4]

    # DF[0..3] = (right - left) / dx
    vsubpd  %ymm4, %ymm5, %ymm8
    vmulpd  %ymm10, %ymm8, %ymm8      # ymm10 = 1/dx broadcast
    # DF[4] = (right[4] - left[4]) / dx
    vsubsd  %xmm6, %xmm7, %xmm9
    vmulsd  %xmm10, %xmm9, %xmm9

    # Save DF[0..3] to stack as doubles
    vextractf128 $1, %ymm8, %xmm10
    vmovsd  %xmm8, 0(%rsp)
    vpermilpd $1, %xmm8, %xmm11
    vmovsd  %xmm11, 8(%rsp)
    vmovsd  %xmm10, 16(%rsp)
    vpermilpd $1, %xmm10, %xmm11
    vmovsd  %xmm11, 24(%rsp)

    # Now compute U = a*U0 + b*Us + theta*(-DF)

    # --- rho component ---
    vmovsd  0(%rcx), %xmm0            # rho0
    vmovsd  0(%rdx), %xmm1            # rho_s
    vmulsd  %xmm8, %xmm0, %xmm0       # a*rho0
    vmulsd  %xmm9, %xmm1, %xmm1       # b*rho_s
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  0(%rsp), %xmm2            # DF[0]
    vmulsd  %xmm13, %xmm2, %xmm2      # -theta/dx * DF[0]
    vaddsd  %xmm2, %xmm0, %xmm0       # rho_tilde

    # --- mx component ---
    vmovsd  8(%rcx), %xmm1            # vx0
    vmovsd  0(%rcx), %xmm2            # rho0
    vmulsd  %xmm2, %xmm1, %xmm1       # mx0
    vmulsd  %xmm8, %xmm1, %xmm1       # a*mx0
    vmovsd  8(%rdx), %xmm3            # vx_s
    vmovsd  0(%rdx), %xmm4            # rho_s
    vmulsd  %xmm4, %xmm3, %xmm3       # mx_s
    vmulsd  %xmm9, %xmm3, %xmm3       # b*mx_s
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  8(%rsp), %xmm2            # DF[1]
    vmulsd  %xmm13, %xmm2, %xmm2      # -theta/dx * DF[1]
    vaddsd  %xmm2, %xmm1, %xmm1       # mx_tilde

    # --- my component ---
    vmovsd  16(%rcx), %xmm3           # vy0
    vmovsd  0(%rcx), %xmm4            # rho0
    vmulsd  %xmm4, %xmm3, %xmm3       # my0
    vmulsd  %xmm8, %xmm3, %xmm3       # a*my0
    vmovsd  16(%rdx), %xmm5           # vy_s
    vmovsd  0(%rdx), %xmm6            # rho_s
    vmulsd  %xmm6, %xmm5, %xmm5       # my_s
    vmulsd  %xmm9, %xmm5, %xmm5       # b*my_s
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  16(%rsp), %xmm2           # DF[2]
    vmulsd  %xmm13, %xmm2, %xmm2      # -theta/dx * DF[2]
    vaddsd  %xmm2, %xmm3, %xmm3       # my_tilde

    # --- mz component ---
    vmovsd  24(%rcx), %xmm4           # vz0
    vmovsd  0(%rcx), %xmm5            # rho0
    vmulsd  %xmm5, %xmm4, %xmm4       # mz0
    vmulsd  %xmm8, %xmm4, %xmm4       # a*mz0
    vmovsd  24(%rdx), %xmm6           # vz_s
    vmovsd  0(%rdx), %xmm7            # rho_s
    vmulsd  %xmm7, %xmm6, %xmm6       # mz_s
    vmulsd  %xmm9, %xmm6, %xmm6       # b*mz_s
    vaddsd  %xmm6, %xmm4, %xmm4
    vmovsd  24(%rsp), %xmm2           # DF[3]
    vmulsd  %xmm13, %xmm2, %xmm2      # -theta/dx * DF[3]
    vaddsd  %xmm2, %xmm4, %xmm4       # mz_tilde

    # --- E component (total energy) ---
    vmovsd  32(%rcx), %xmm5           # q0
    vmovsd  0(%rcx), %xmm6            # rho0
    vmulsd  %xmm6, %xmm5, %xmm5       # E0
    vmulsd  %xmm8, %xmm5, %xmm5       # a*E0
    vmovsd  32(%rdx), %xmm6           # q_s
    vmovsd  0(%rdx), %xmm7            # rho_s
    vmulsd  %xmm7, %xmm6, %xmm6       # E_s
    vmulsd  %xmm9, %xmm6, %xmm6       # b*E_s
    vaddsd  %xmm6, %xmm5, %xmm5
    vmulsd  %xmm13, %xmm9, %xmm6      # -theta/dx * DF[4]
    vaddsd  %xmm6, %xmm5, %xmm5       # E_tilde

    # Now compute final cell values:
    # rho+ = max(rho_tilde, rho_min)
    vmaxsd  %xmm14, %xmm0, %xmm0      # rho+ in xmm0
    # u+ = m / rho+
    vdivsd  %xmm0, %xmm1, %xmm1       # ux+
    vdivsd  %xmm0, %xmm3, %xmm3       # uy+
    vdivsd  %xmm0, %xmm4, %xmm4       # uz+
    # q+ = max(e_min, E_tilde / rho+)
    vdivsd  %xmm0, %xmm5, %xmm5       # E/rho
    vmaxsd  %xmm15, %xmm5, %xmm5      # q+
    # k+ = 0.5*(ux^2+uy^2+uz^2)
    vmulpd  %xmm1, %xmm1, %xmm6
    vmulpd  %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmulpd  %xmm4, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm6, %xmm6
    vmovsd  .Lhalf(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6       # k+
    # e+ = max(e_min, q+ - k+)
    vsubsd  %xmm6, %xmm5, %xmm6
    vmaxsd  %xmm15, %xmm6, %xmm6      # e+

    # Store results to s
    vmovsd  %xmm0, 0(%rdx)            # rho+
    vmovsd  %xmm1, 8(%rdx)            # ux+
    vmovsd  %xmm3, 16(%rdx)           # uy+
    vmovsd  %xmm4, 24(%rdx)           # uz+
    vmovsd  %xmm5, 32(%rdx)           # q+
    vmovsd  %xmm6, 40(%rdx)           # e+

    inc    %rbx
    jmp    .Lloop

.Ldone:
    add    $64, %rsp
    pop    %rbp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .section .rodata
    .align 16
.Lone:
    .double 1.0
.Lhalf:
    .double 0.5
    .size spark_rkupdate, .-spark_rkupdate
