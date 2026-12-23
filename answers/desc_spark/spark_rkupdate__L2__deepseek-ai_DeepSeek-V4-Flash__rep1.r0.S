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
    sub    $8, %rsp

    mov    %rdi, %rbp        # n
    mov    %rsi, %r12        # s0
    mov    %rdx, %r13        # s
    mov    %rcx, %r14        # flux

    # Compute constants
    vmulpd  %xmm4, %xmm0, %xmm7      # theta = c3*dt
    vmovapd %xmm2, %xmm8             # a = c1
    vmovapd %xmm3, %xmm9             # b = c2
    vmovapd .Lone, %xmm10
    vdivpd  %xmm1, %xmm10, %xmm10    # 1/dx
    vmulpd  %xmm7, %xmm10, %xmm11    # theta/dx
    vxorpd  %xmm12, %xmm12, %xmm12
    vsubpd  %xmm11, %xmm12, %xmm13   # -theta/dx

    # Broadcast constants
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

    # Load s0
    vmovupd 0(%rcx), %ymm0            # rho0,vx0,vy0,vz0
    vmovsd  32(%rcx), %xmm1           # q0

    # Load s
    vmovupd 0(%rdx), %ymm2            # rho_s,vx_s,vy_s,vz_s
    vmovsd  32(%rdx), %xmm3           # q_s

    # Load fluxes
    vmovupd 0(%rsi), %ymm4            # left 4
    vmovsd  32(%rsi), %xmm5           # left 5th
    vmovupd 0(%rdi), %ymm6            # right 4
    vmovsd  32(%rdi), %xmm7           # right 5th

    # DF[0..3]
    vsubpd  %ymm4, %ymm6, %ymm8
    vmulpd  %ymm10, %ymm8, %ymm8      # DF[0..3] (ymm10 has 1/dx broadcast)
    # DF[4]
    vsubsd  %xmm5, %xmm7, %xmm9
    vmulsd  %xmm10, %xmm9, %xmm9      # DF[4]

    # Extract DF components to xmm registers
    vmovsd  %xmm8, %xmm11             # DF[0]
    vextractf128 $1, %ymm8, %xmm12
    vpermilpd $1, %xmm8, %xmm13       # DF[1]
    vpermilpd $1, %xmm12, %xmm14      # DF[3]
    vmovsd  %xmm12, %xmm15            # DF[2]
    # Now: DF[0]=xmm11, DF[1]=xmm13, DF[2]=xmm15, DF[3]=xmm14, DF[4]=xmm9

    # Compute conservative variables for U0
    # rho0, vx0, vy0, vz0 already in ymm0; but we need scalars
    vmovsd 0(%rcx), %xmm0
    vmovsd 8(%rcx), %xmm1
    vmovsd 16(%rcx), %xmm2
    vmovsd 24(%rcx), %xmm3
    vmovsd 32(%rcx), %xmm4

    # mx0 = rho0*vx0, etc.
    vmulsd %xmm0, %xmm1, %xmm1        # mx0 (clobbers vx0)
    vmulsd %xmm0, %xmm2, %xmm2        # my0
    vmulsd %xmm0, %xmm3, %xmm3        # mz0
    vmulsd %xmm0, %xmm4, %xmm4        # E0

    # For s
    vmovsd 0(%rdx), %xmm5             # rho_s
    vmovsd 8(%rdx), %xmm6             # vx_s
    vmovsd 16(%rdx), %xmm7            # vy_s
    vmovsd 24(%rdx), %xmm8            # vz_s
    vmovsd 32(%rdx), %xmm9            # q_s

    vmulsd %xmm5, %xmm6, %xmm6        # mx_s
    vmulsd %xmm5, %xmm7, %xmm7        # my_s
    vmulsd %xmm5, %xmm8, %xmm8        # mz_s
    vmulsd %xmm5, %xmm9, %xmm9        # E_s

    # Now compute U = a*U0 + b*Us + theta*(-DF)
    # rho
    vmovapd %xmm8, %xmm10             # a
    vmovsd  0(%rcx), %xmm0            # rho0 (reload)
    vmulsd  %xmm0, %xmm10, %xmm0      # a*rho0
    vmovsd  0(%rdx), %xmm2            # rho_s
    vmulsd  %xmm2, %xmm9, %xmm2       # b*rho_s
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm13, %xmm11, %xmm1     # theta*(-DF[0])
    vaddsd  %xmm1, %xmm0, %xmm0       # rho_tilde

    # mx
    vmovsd  8(%rcx), %xmm1            # vx0
    vmovsd  0(%rcx), %xmm2            # rho0
    vmulsd  %xmm2, %xmm1, %xmm1       # mx0
    vmulsd  %xmm1, %xmm10, %xmm1      # a*mx0
    vmovsd  8(%rdx), %xmm3            # vx_s
    vmovsd  0(%rdx), %xmm4            # rho_s
    vmulsd  %xmm4, %xmm3, %xmm3       # mx_s
    vmulsd  %xmm3, %xmm9, %xmm3       # b*mx_s
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm13, %xmm13, %xmm2     # theta*(-DF[1]) - clobbered DF[1]!
    # Need DF[1] from somewhere else. Save DF values on stack.
    # Instead we'll save DF[1..3] to stack early.

    # Better to store DF values to stack at start of iteration
    # We'll allocate stack for 4 doubles (DF0-3) + one for tmp
    # But stack pointer might not be aligned; we allocated 8 already,
    # we can use that for stack scratch.

    # I'll write clean version:

    # Clean implementation follows (I'll write it fresh):
    # The structure is correct; just need careful register management.

    # Reset and go clean:
