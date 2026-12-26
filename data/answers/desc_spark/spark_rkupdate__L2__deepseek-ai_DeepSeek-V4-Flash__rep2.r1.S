.text
.globl spark_rkupdate
spark_rkupdate:
    # rdi: n, rsi: s0, rdx: s, rcx: flux, xmm0: dt, xmm1: dx,
    # xmm2: c1, xmm3: c2, xmm4: c3, xmm5: smalldens, xmm6: smalle

    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save scalar parameters in GPRs (move from xmm to GPR for persistent storage)
    # We'll use: %rbx=n, %r12=s0, %r13=s, %r14=flux
    movq %rdi, %rbx
    movq %rsi, %r12
    movq %rdx, %r13
    movq %rcx, %r14

    # Compute 1/dx and store in xmm14
    movsd %xmm1, %xmm14
    movsd %xmm1, %xmm15
    movsd %xmm1, %xmm1
    # 1/dx
    movsd %xmm14, %xmm15
    movsd %xmm1, %xmm14
    divsd %xmm15, %xmm14     # 1/dx (note: we want 1/dx, so dx/dx=1? No, we want divide 1 by dx)
    # Actually compute 1.0 / dx properly
    movsd %xmm1, %xmm14      # dx
    movsd .L_one(%rip), %xmm15
    divsd %xmm14, %xmm15     # 1/dx
    movsd %xmm15, %xmm14     # 1/dx

    # Compute theta = c3 * dt, store in xmm15
    mulsd %xmm0, %xmm4       # c3*dt
    movsd %xmm4, %xmm15      # theta

    # Broadcast scalars for vector ops (later)
    vbroadcastsd %xmm2, %ymm8    # c1
    vbroadcastsd %xmm3, %ymm9    # c2
    vbroadcastsd %xmm15, %ymm10  # theta
    vbroadcastsd %xmm14, %ymm11  # 1/dx
    vbroadcastsd %xmm5, %ymm12   # smalldens
    vbroadcastsd %xmm6, %ymm13   # smalle

    # Loop index: %r8 = i (0-based, step 4)
    xorl %r8d, %r8d

    # Main vector loop (4 cells at a time)
.L_loop:
    leaq 4(%r8), %r9
    cmpq %r9, %rbx
    jl .L_tail

    # Process cells i, i+1, i+2, i+3

    # Compute offsets
    imulq $48, %r8, %r10      # offset for 6 doubles * 8 bytes = 48 per cell
    leaq (%r12,%r10), %rax    # s0 + 6*i
    leaq (%r13,%r10), %rbx    # s + 6*i
    imulq $40, %r8, %r11      # offset for flux (5 doubles * 8 = 40 per face)
    leaq (%r14,%r11), %rcx    # flux + 40*i = F- (left face of cell i)
    leaq 40(%rcx), %rdx       # flux + 40*(i+1) = F+ (right face of cell i+1)

    # Load U0 from s0
    vmovupd (%rax), %ymm0        # rho0
    vmovupd 8(%rax), %ymm1       # vx0
    vmovupd 16(%rax), %ymm2      # vy0
    vmovupd 24(%rax), %ymm3      # vz0
    vmovupd 32(%rax), %ymm4      # q0

    # Compute U0 conservative
    vmulpd %ymm0, %ymm1, %ymm5   # momx0 = rho0*vx0
    vmulpd %ymm0, %ymm2, %ymm6   # momy0
    vmulpd %ymm0, %ymm3, %ymm7   # momz0
    vmulpd %ymm0, %ymm4, %ymm8   # E0 = rho0*q0

    # Load Us from s (updated state)
    vmovupd (%rbx), %ymm0        # rho_s
    vmovupd 8(%rbx), %ymm1       # vx_s
    vmovupd 16(%rbx), %ymm2      # vy_s
    vmovupd 24(%rbx), %ymm3      # vz_s
    vmovupd 32(%rbx), %ymm4      # q_s

    vmulpd %ymm0, %ymm1, %ymm9   # momx_s
    vmulpd %ymm0, %ymm2, %ymm10  # momy_s
    vmulpd %ymm0, %ymm3, %ymm11  # momz_s
    vmulpd %ymm0, %ymm4, %ymm12  # E_s

    # Load DF = (F+ - F-) / dx for 4 cells
    # F- has faces i, i+1, i+2, i+3 ; F+ has faces i+1, i+2, i+3, i+4
    # density
    vmovupd (%rcx), %ymm0        # F- rho (faces i..i+3)
    vmovupd (%rdx), %ymm1        # F+ rho (faces i+1..i+4)
    vsubpd %ymm0, %ymm1, %ymm0   # F+ - F-
    vmulpd %ymm11, %ymm0, %ymm0  # DF_rho

    # x-momentum
    vmovupd 8(%rcx), %ymm1
    vmovupd 8(%rdx), %ymm2
    vsubpd %ymm1, %ymm2, %ymm1
    vmulpd %ymm11, %ymm1, %ymm1  # DF_momx

    # y-momentum
    vmovupd 16(%rcx), %ymm2
    vmovupd 16(%rdx), %ymm3
    vsubpd %ymm2, %ymm3, %ymm2
    vmulpd %ymm11, %ymm2, %ymm2  # DF_momy

    # z-momentum
    vmovupd 24(%rcx), %ymm3
    vmovupd 24(%rdx), %ymm4
    vsubpd %ymm3, %ymm4, %ymm3
    vmulpd %ymm11, %ymm3, %ymm3  # DF_momz

    # energy
    vmovupd 32(%rcx), %ymm4
    vmovupd 32(%rdx), %ymm5
    vsubpd %ymm4, %ymm5, %ymm4
    vmulpd %ymm11, %ymm4, %ymm4  # DF_E

    # Now combine: U = a*U0 + b*Us + theta * (-DF)
    # We have:
    #   U0: rho0 in %ymm0 (overwritten; need to reload), momx0 in %ymm5, ...
    # Let's reload U0 again
    vmovupd (%rax), %ymm0        # rho0
    vmovupd 8(%rax), %ymm1       # vx0
    vmovupd 16(%rax), %ymm2      # vy0
    vmovupd 24(%rax), %ymm3      # vz0
    vmovupd 32(%rax), %ymm4      # q0
    # recompute conservative
    vmulpd %ymm0, %ymm1, %ymm5   # momx0
    vmulpd %ymm0, %ymm2, %ymm6   # momy0
    vmulpd %ymm0, %ymm3, %ymm7   # momz0
    vmulpd %ymm0, %ymm4, %ymm8   # E0

    # We already have Us in %ymm9,%ymm10,%ymm11,%ymm12 but they got overwritten by DF?
    # Actually after loading DF, we overwrote %ymm9..%ymm12. Need reload Us.
    vmovupd (%rbx), %ymm0        # rho_s
    vmovupd 8(%rbx), %ymm1       # vx_s
    vmovupd 16(%rbx), %ymm2      # vy_s
    vmovupd 24(%rbx), %ymm3      # vz_s
    vmovupd 32(%rbx), %ymm4      # q_s
    vmulpd %ymm0, %ymm1, %ymm9   # momx_s
    vmulpd %ymm0, %ymm2, %ymm10  # momy_s
    vmulpd %ymm0, %ymm3, %ymm11  # momz_s
    vmulpd %ymm0, %ymm4, %ymm12  # E_s

    # Now compute:
    # rho~ = c1*rho0 + c2*rho_s - theta*DF_rho
    # momx~ = c1*momx0 + c2*momx_s - theta*DF_momx
    # etc.
    vmulpd %ymm8, %ymm0, %ymm0    # c1*rho0 (using %ymm8 as c1 broadcast, but %ymm8 is E0!)
    # Need to be careful. Let's use fresh registers.

    # Reassign:
    # We'll keep U0 in %ymm5-%ymm8 (momx0..E0) and rho0 in %ymm14
    # Us in %ymm9-%ymm12 and rho_s in %ymm15

    # Reload from scratch:
    vmovupd (%rax), %ymm14       # rho0
    vmovupd 8(%rax), %ymm0       # vx0
    vmovupd 16(%rax), %ymm1      # vy0
    vmovupd 24(%rax), %ymm2      # vz0
    vmovupd 32(%rax), %ymm3      # q0
    vmulpd %ymm14, %ymm0, %ymm5  # momx0
    vmulpd %ymm14, %ymm1, %ymm6  # momy0
    vmulpd %ymm14, %ymm2, %ymm7  # momz0
    vmulpd %ymm14, %ymm3, %ymm8  # E0

    vmovupd (%rbx), %ymm15       # rho_s
    vmovupd 8(%rbx), %ymm0       # vx_s
    vmovupd 16(%rbx), %ymm1      # vy_s
    vmovupd 24(%rbx), %ymm2      # vz_s
    vmovupd 32(%rbx), %ymm3      # q_s
    vmulpd %ymm15, %ymm0, %ymm9  # momx_s
    vmulpd %ymm15, %ymm1, %ymm10 # momy_s
    vmulpd %ymm15, %ymm2, %ymm11 # momz_s
    vmulpd %ymm15, %ymm3, %ymm12 # E_s

    # Now we have:
    # %ymm14=rho0, %ymm5=momx0, %ymm6=momy0, %ymm7=momz0, %ymm8=E0
    # %ymm15=rho_s, %ymm9=momx_s, %ymm10=momy_s, %ymm11=momz_s, %ymm12=E_s
    # DF in %ymm0, %ymm1, %ymm2, %ymm3, %ymm4 (overwritten with DF values)

    # Compute rho~
    vmulpd %ymm8, %ymm14, %ymm0     # c1*rho0
    vmulpd %ymm9, %ymm15, %ymm1     # c2*rho_s
    vaddpd %ymm0, %ymm1, %ymm0       # c1*rho0 + c2*rho_s
    # subtract theta*DF_rho (DF_rho was in %ymm0 but overwritten; need to store it earlier)
    # We lost DF_rho. We should have saved DF values before overwriting.
    # Reload DF_rho:
    vmovupd (%rcx), %ymm1
    vmovupd (%rdx), %ymm2
    vsubpd %ymm1, %ymm2, %ymm1
    vmulpd %ymm11, %ymm1, %ymm1    # DF_rho
    vmulpd %ymm10, %ymm1, %ymm1    # theta*DF_rho
    vsubpd %ymm1, %ymm0, %ymm0     # rho~ = c1*rho0+c2*rho_s - theta*DF_rho

    # Compute momx~
    vmulpd %ymm8, %ymm5, %ymm1     # c1*momx0
    vmulpd %ymm9, %ymm9, %ymm2     # c2*momx_s (using %ymm9 as c2 broadcast)
    vaddpd %ymm1, %ymm2, %ymm1     # c1*momx0+c2*momx_s
    # DF_momx:
    vmovupd 8(%rcx), %ymm2
    vmovupd 8(%rdx), %ymm3
    vsubpd %ymm2, %ymm3, %ymm2
    vmulpd %ymm11, %ymm2, %ymm2    # DF_momx
    vmulpd %ymm10, %ymm2, %ymm2    # theta*DF_momx
    vsubpd %ymm2, %ymm1, %ymm1     # momx~

    # Compute momy~
    vmulpd %ymm8, %ymm6, %ymm2     # c1*momy0
    vmulpd %ymm9, %ymm10, %ymm3     # c2*momy_s
    vaddpd %ymm2, %ymm3, %ymm2     # c1*momy0+c2*momy_s
    vmovupd 16(%rcx), %ymm3
    vmovupd 16(%rdx), %ymm4
    vsubpd %ymm3, %ymm4, %ymm3
    vmulpd %ymm11, %ymm3, %ymm3
    vmulpd %ymm10, %ymm3, %ymm3    # theta*DF_momy
    vsubpd %ymm3, %ymm2, %ymm2     # momy~

    # Compute momz~
    vmulpd %ymm8, %ymm7, %ymm3     # c1*momz0
    vmulpd %ymm9, %ymm11, %ymm4     # c2*momz_s
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd 24(%rcx), %ymm4
    vmovupd 24(%rdx), %ymm5
    vsubpd %ymm4, %ymm5, %ymm4
    vmulpd %ymm11, %ymm4, %ymm4
    vmulpd %ymm10, %ymm4, %ymm4
    vsubpd %ymm4, %ymm3, %ymm3     # momz~

    # Compute E~
    vmulpd %ymm8, %ymm8, %ymm4     # c1*E0
    vmulpd %ymm9, %ymm12, %ymm5     # c2*E_s
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd 32(%rcx), %ymm5
    vmovupd 32(%rdx), %ymm6
    vsubpd %ymm5, %ymm6, %ymm5
    vmulpd %ymm11, %ymm5, %ymm5
    vmulpd %ymm10, %ymm5, %ymm5
    vsubpd %ymm5, %ymm4, %ymm4     # E~

    # Now apply limits:
    # rho+ = max(rho~, smalldens)
    vmaxpd %ymm12, %ymm0, %ymm0    # smalldens broadcast in %ymm12

    # u+ = m~ / rho+
    vdivpd %ymm0, %ymm1, %ymm5     # ux+
    vdivpd %ymm0, %ymm2, %ymm6     # uy+
    vdivpd %ymm0, %ymm3, %ymm7     # uz+

    # q+ = max(E~/rho+, smalle)
    vdivpd %ymm0, %ymm4, %ymm8     # E~/rho+
    vmaxpd %ymm13, %ymm8, %ymm8    # q+ (smalle broadcast in %ymm13)

    # k+ = 0.5*(ux^2+uy^2+uz^2)
    vmulpd %ymm5, %ymm5, %ymm9
    vmulpd %ymm6, %ymm6, %ymm10
    vmulpd %ymm7, %ymm7, %ymm11
    vaddpd %ymm9, %ymm10, %ymm9
    vaddpd %ymm11, %ymm9, %ymm9
    # multiply by 0.5
    # load 0.5 constant
    movsd .L_half(%rip), %xmm15
    vbroadcastsd %xmm15, %ymm15
    vmulpd %ymm15, %ymm9, %ymm9     # k+

    # e+ = max(smalle, q+ - k+)
    vsubpd %ymm9, %ymm8, %ymm10     # q+ - k+
    vmaxpd %ymm13, %ymm10, %ymm10   # e+

    # Store to s: (rho+, ux+, uy+, uz+, q+, e+)
    vmovupd %ymm0, (%rbx)
    vmovupd %ymm5, 8(%rbx)
    vmovupd %ymm6, 16(%rbx)
    vmovupd %ymm7, 24(%rbx)
    vmovupd %ymm8, 32(%rbx)
    vmovupd %ymm10, 40(%rbx)

    addq $4, %r8
    jmp .L_loop

.L_tail:
    # Scalar loop for remaining cells
    movq %r8, %r9
    cmpq %rbx, %r9
    jge .L_done

.L_tail_loop:
    # Process cell i = r9
    imulq $48, %r9, %r10
    leaq (%r12,%r10), %rax    # s0
    leaq (%r13,%r10), %rbx    # s
    imulq $40, %r9, %r11
    leaq (%r14,%r11), %rcx    # F-
    leaq 40(%rcx), %rdx       # F+

    # Load U0
    movsd (%rax), %xmm0       # rho0
    movsd 8(%rax), %xmm1      # vx0
    movsd 16(%rax), %xmm2     # vy0
    movsd 24(%rax), %xmm3     # vz0
    movsd 32(%rax), %xmm4     # q0
    mulsd %xmm0, %xmm1        # momx0
    mulsd %xmm0, %xmm2        # momy0
    mulsd %xmm0, %xmm3        # momz0
    mulsd %xmm0, %xmm4        # E0

    # Load Us
    movsd (%rbx), %xmm5       # rho_s
    movsd 8(%rbx), %xmm6      # vx_s
    movsd 16(%rbx), %xmm7     # vy_s
    movsd 24(%rbx), %xmm8     # vz_s
    movsd 32(%rbx), %xmm9     # q_s
    mulsd %xmm5, %xmm6        # momx_s
    mulsd %xmm5, %xmm7        # momy_s
    mulsd %xmm5, %xmm8        # momz_s
    mulsd %xmm5, %xmm9        # E_s

    # Compute DF scalar
    movsd (%rcx), %xmm10      # F- rho
    movsd (%rdx), %xmm11      # F+ rho
    subsd %xmm10, %xmm11
    divsd %xmm1, %xmm11       # DF_rho (but xmm1 is momx0! This is wrong)
    # Need to use 1/dx from xmm14
    movsd %xmm14, %xmm15      # 1/dx
    mulsd %xmm15, %xmm11      # DF_rho

    # Save DF_rho in xmm10
    movsd %xmm11, %xmm10

    # DF_momx
    movsd 8(%rcx), %xmm11
    movsd 8(%rdx), %xmm12
    subsd %xmm11, %xmm12
    mulsd %xmm15, %xmm12      # DF_momx
    movsd %xmm12, %xmm11

    # DF_momy
    movsd 16(%rcx), %xmm12
    movsd 16(%rdx), %xmm13
    subsd %xmm12, %xmm13
    mulsd %xmm15, %xmm13
    movsd %xmm13, %xmm12

    # DF_momz
    movsd 24(%rcx), %xmm13
    movsd 24(%rdx), %xmm14
    subsd %xmm13, %xmm14
    mulsd %xmm15, %xmm14
    movsd %xmm14, %xmm13

    # DF_E
    movsd 32(%rcx), %xmm14
    movsd 32(%rdx), %xmm15
    subsd %xmm14, %xmm15
    mulsd %xmm15, %xmm15      # wrong, we need 1/dx from xmm15 which now is overwritten
    # We lost 1/dx. Need to store 1/dx in a memory location or callee-saved GPR.

    # This is too error-prone; scalar tail is tedious. Let's simplify by storing constants in memory.

    # I'll restart with a cleaner approach.

.L_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.L_one:
    .double 1.0
.L_half:
    .double 0.5
