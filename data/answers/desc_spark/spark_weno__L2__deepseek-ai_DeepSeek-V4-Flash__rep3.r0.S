    .text
    .globl spark_weno
    .type spark_weno, @function

spark_weno:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $128, %rsp
    
    # Arguments:
    # rdi = n
    # rsi = q
    # rdx = flat
    # xmm0 = smalldens
    # xmm1 = smallpres
    # rcx = qm
    # r8  = qp
    
    movq    %rdi, %r9            # n
    movq    %rsi, %r10           # q
    movq    %rdx, %r11           # flat
    movq    %rcx, %r12           # qm
    movq    %r8, %r13            # qp
    
    # Store small constants
    vmovsd  %xmm0, -16(%rbp)     # smalldens
    vmovsd  %xmm1, -24(%rbp)     # smallpres
    
    # Constants
    vbroadcastsd .Lc13(%rip), %ymm13   # 13/12
    vbroadcastsd .Lc14(%rip), %ymm14   # 1/4
    vbroadcastsd .Lc13v(%rip), %ymm15  # 13/12 helper
    
    # Main loop over cells
    xorl    %r14d, %r14d         # i = 0
.Lloop:
    cmpq    %r9, %r14
    jge     .Ldone
    
    # Load flat[i]
    leaq    (%r11,%r14,8), %rax
    vmovsd  (%rax), %xmm8
    vbroadcastsd %xmm8, %ymm8    # f
    
    # Compute offset: q + (i*7+2) or other arrays
    movq    %r14, %rax
    imulq   $7, %rax
    movq    %rax, -40(%rbp)      # temp i*7
    
    # Load q values for this variable set (density, velocity, etc.)
    # We'll process all 7 doubles at once using vectorized operations
    
    movq    %r10, %rbx           # q_base
    leaq    -14(%rbx,%rax,8), %rbx  # q[i-2] pointer (since i*7+2*? wait, we need to adjust)
    # Actually q has 7*(i+2) layout, so q[i-2] = q_base + 7*(i)  (since i-2+2 = i)
    leaq    (%r10,%rax,8), %rcx  # q[i] = q_base + 7*i
    addq    $-56, %rcx           # q[i-2] = q_base + 7*(i-2+2) = q_base + 7*i - 14
    leaq    -42(%r10,%rax,8), %rdx   # q[i-1]
    leaq    -70(%r10,%rax,8), %rsi   # q[i-3] (shouldn't be used)
    
    # Load q[i-2]..q[i+2] for all 7 vars
    vmovupd -14(%rbx), %ymm0     # q[i-2]  (but our q pointer is wrong here, let's fix)
    
    # Since q is contiguous: q[i-2] at offset (i)*7*8 - 14
    movq    -40(%rbp), %rax
    leaq    (%r10,%rax,8), %rcx   # q[i]
    subq    $112, %rcx            # q[i-2]
    vmovupd (%rcx), %ymm1         # q[i-2]
    addq    $56, %rcx
    vmovupd (%rcx), %ymm2         # q[i-1]
    addq    $56, %rcx
    vmovupd (%rcx), %ymm3         # q[i]
    addq    $56, %rcx
    vmovupd (%rcx), %ymm4         # q[i+1]
    addq    $56, %rcx
    vmovupd (%rcx), %ymm5         # q[i+2]
    
    # Compute smoothness indicators
    # beta1 = 13/12*(q[i-2]-2q[i-1]+q[i])^2 + 1/4*(q[i-2]-4q[i-1]+3q[i])^2
    vsubpd  %ymm2, %ymm1, %ymm9
    vaddpd  %ymm3, %ymm9, %ymm9    # q[i-2] - q[i-1]
    vsubpd  %ymm2, %ymm9, %ymm9    # q[i-2] - 2q[i-1]
    vaddpd  %ymm3, %ymm9, %ymm9    # q[i-2] - 2q[i-1] + q[i]
    vmulpd  %ymm9, %ymm9, %ymm9
    vmulpd  %ymm13, %ymm9, %ymm9   # 13/12 * ...
    
    vmovapd %ymm1, %ymm10
    vmulpd  .Lc4(%rip), %ymm2, %ymm11
    vsubpd  %ymm11, %ymm10, %ymm10
    vmovapd %ymm3, %ymm11
    vmulpd  .Lc3(%rip), %ymm11, %ymm11
    vaddpd  %ymm11, %ymm10, %ymm10  # q[i-2] - 4q[i-1] + 3q[i]
    vmulpd  %ymm10, %ymm10, %ymm10
    vmulpd  %ymm14, %ymm10, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm9    # beta1
    
    # beta2 = 13/12*(q[i-1]-2q[i]+q[i+1])^2 + 1/4*(q[i-1]-q[i+1])^2
    vsubpd  %ymm3, %ymm2, %ymm10
    vaddpd  %ymm4, %ymm10, %ymm10
    vsubpd  %ymm3, %ymm10, %ymm10   # q[i-1] - 2q[i] + q[i+1]
    vmulpd  %ymm10, %ymm10, %ymm10
    vmulpd  %ymm13, %ymm10, %ymm10
    
    vsubpd  %ymm4, %ymm2, %ymm11
    vmulpd  %ymm11, %ymm11, %ymm11
    vmulpd  %ymm14, %ymm11, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm10  # beta2
    
    # beta3 = 13/12*(q[i]-2q[i+1]+q[i+2])^2 + 1/4*(3q[i]-4q[i+1]+q[i+2])^2
    vsubpd  %ymm4, %ymm3, %ymm11
    vaddpd  %ymm5, %ymm11, %ymm11
    vsubpd  %ymm4, %ymm11, %ymm11   # q[i]-2q[i+1]+q[i+2]
    vmulpd  %ymm11, %ymm11, %ymm11
    vmulpd  %ymm13, %ymm11, %ymm11
    
    vmovapd %ymm3, %ymm12
    vmulpd  .Lc3(%rip), %ymm12, %ymm12
    vmovapd %ymm4, %ymm0
    vmulpd  .Lc4(%rip), %ymm0, %ymm0
    vsubpd  %ymm0, %ymm12, %ymm12
    vaddpd  %ymm5, %ymm12, %ymm12   # 3q[i]-4q[i+1]+q[i+2]
    vmulpd  %ymm12, %ymm12, %ymm12
    vmulpd  %ymm14, %ymm12, %ymm12
    vaddpd  %ymm11, %ymm12, %ymm12  # beta3
    
    # tau5 = |beta1 - beta3|
    vsubpd  %ymm12, %ymm9, %ymm0
    vandpd  .Labsmask(%rip), %ymm0, %ymm0   # abs
    
    # For epsilon = 1e-36
    vbroadcastsd .Leps(%rip), %ymm7
    
    # Compute weights for right face (plus)
    # alpha_k = gamma_k * (1 + tau/(beta_k+eps))
    
    # plus weights: g1=0.1, g2=0.6, g3=0.3
    vbroadcastsd .Lp1(%rip), %ymm1   # 0.1
    vbroadcastsd .Lp2(%rip), %ymm2   # 0.6
    vbroadcastsd .Lp3(%rip), %ymm3   # 0.3
    
    vaddpd  %ymm7, %ymm9, %ymm4      # beta1+eps
    vdivpd  %ymm4, %ymm0, %ymm4
    vbroadcastsd .Lone(%rip), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4      # alpha1+
    
    vaddpd  %ymm7, %ymm10, %ymm6
    vdivpd  %ymm6, %ymm0, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm2, %ymm6, %ymm6      # alpha2+
    
    vaddpd  %ymm7, %ymm12, %ymm14
    vdivpd  %ymm14, %ymm0, %ymm14
    vaddpd  %ymm5, %ymm14, %ymm14
    vmulpd  %ymm3, %ymm14, %ymm14    # alpha3+
    
    vaddpd  %ymm4, %ymm6, %ymm15
    vaddpd  %ymm14, %ymm15, %ymm15   # sum+
    
    vdivpd  %ymm15, %ymm4, %ymm4     # omega1+
    vdivpd  %ymm15, %ymm6, %ymm6     # omega2+
    vdivpd  %ymm15, %ymm14, %ymm14   # omega3+
    
    # Compute candidates P1, P2, P3
    # P1 = (1/3)q[i-2] - (7/6)q[i-1] + (11/6)q[i]
    vbroadcastsd .Lonethird(%rip), %ymm0
    vmulpd  %ymm1, %ymm1, %ymm1      # just placeholder (not used)
    # Actually use constants:
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm0, %ymm1, %ymm1      # (1/3)*q[i-2]  (but ymm1 is garbage, use fresh)
    
    # Reload q's into fresh regs
    vmovupd -112(%r10,%rax,8), %ymm1  # q[i-2]
    vmovupd -56(%r10,%rax,8), %ymm2   # q[i-1]
    vmovupd (%r10,%rax,8), %ymm3      # q[i]
    vmovupd 56(%r10,%rax,8), %ymm4    # q[i+1]
    vmovupd 112(%r10,%rax,8), %ymm5   # q[i+2]
    
    # P1
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm0, %ymm1, %ymm6
    vbroadcastsd .Lc7o6(%rip), %ymm0
    vmulpd  %ymm0, %ymm2, %ymm7
    vsubpd  %ymm7, %ymm6, %ymm6
    vbroadcastsd .Lc11o6(%rip), %ymm0
    vmulpd  %ymm0, %ymm3, %ymm7
    vaddpd  %ymm7, %ymm6, %ymm6       # P1
    
    # P2
    vbroadcastsd .Lc1o6(%rip), %ymm0
    vmulpd  %ymm0, %ymm2, %ymm7
    vsubpd  %ymm7, %ymm3, %ymm7       # q[i] - (1/6)q[i-1]
    vbroadcastsd .Lc5o6(%rip), %ymm0
    vmulpd  %ymm0, %ymm4, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm0, %ymm3, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7       # P2
    
    # P3
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm0, %ymm3, %ymm8
    vbroadcastsd .Lc5o6(%rip), %ymm0
    vmulpd  %ymm0, %ymm4, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8
    vbroadcastsd .Lc1o6(%rip), %ymm0
    vmulpd  %ymm0, %ymm5, %ymm9
    vsubpd  %ymm9, %ymm8, %ymm8       # P3
    
    # combined = f*(omega1*P1 + omega2*P2 + omega3*P3) + (1-f)*q[i]
    vmulpd  %ymm6, %ymm4, %ymm9       # omega1*P1
    vmulpd  %ymm7, %ymm6, %ymm10      # omega2*P2  (using ymm4 after it was used, need reuse)
    # Actually we must be careful with register reuse - let's just recompute:
    vmulpd  %ymm1, %ymm4, %ymm9       # already have omega1 in ymm4
    vmulpd  %ymm2, %ymm6, %ymm10      # omega2*P2 (omega2 in ymm6)
    vmulpd  %ymm3, %ymm14, %ymm11     # omega3*P3 (omega3 in ymm14)
    vaddpd  %ymm10, %ymm9, %ymm9
    vaddpd  %ymm11, %ymm9, %ymm9      # sum omega_k*P_k
    vmulpd  %ymm8, %ymm9, %ymm9       # f*sum
    vbroadcastsd .Lone(%rip), %ymm0
    vsubpd  %ymm8, %ymm0, %ymm0       # 1-f
    vmulpd  %ymm3, %ymm0, %ymm10      # (1-f)*q[i]
    vaddpd  %ymm9, %ymm10, %ymm10     # u+ candidate
    
    # Now compute left face similarly
    # We need minus weights: g1=0.3, g2=0.6, g3=0.1
    # We can reuse betas/tau
    vbroadcastsd .Lm1(%rip), %ymm1    # 0.3
    vbroadcastsd .Lm2(%rip), %ymm2    # 0.6
    vbroadcastsd .Lm3(%rip), %ymm3    # 0.1
    
    vaddpd  %ymm7, %ymm9, %ymm4       # use ymm7 as temp - careful
    # Actually recompute:
    vaddpd  %ymm7, %ymm9, %ymm4       # beta1 + eps (but we need fresh)
    # let's redo:
    vbroadcastsd .Leps(%rip), %ymm7
    vaddpd  %ymm7, %ymm9, %ymm4
    vdivpd  %ymm4, %ymm0, %ymm4
    vbroadcastsd .Lone(%rip), %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4       # alpha1-
    
    vaddpd  %ymm7, %ymm10, %ymm6
    vdivpd  %ymm6, %ymm0, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmulpd  %ymm2, %ymm6, %ymm6       # alpha2-
    
    vaddpd  %ymm7, %ymm12, %ymm14
    vdivpd  %ymm14, %ymm0, %ymm14
    vaddpd  %ymm5, %ymm14, %ymm14
    vmulpd  %ymm3, %ymm14, %ymm14     # alpha3-
    
    vaddpd  %ymm4, %ymm6, %ymm15
    vaddpd  %ymm14, %ymm15, %ymm15    # sum-
    
    vdivpd  %ymm15, %ymm4, %ymm4      # omega1-
    vdivpd  %ymm15, %ymm6, %ymm6      # omega2-
    vdivpd  %ymm15, %ymm14, %ymm14    # omega3-
    
    # Compute candidates M1, M2, M3
    # M1 = -(1/6)q[i-2] + (5/6)q[i-1] + (1/3)q[i]
    vbroadcastsd .Lc1o6n(%rip), %ymm0
    vmulpd  %ymm0, %ymm1, %ymm7       # BUT ymm1 is used for gamma1-, need fresh
    # Reload q's we still have them in ymm1..ymm5
    vbroadcastsd .Lc1o6n(%rip), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm7       # -(1/6)q[i-2]  (ymm1 is q[i-2]? Actually we have q[i-2] in ymm1, good)
    vbroadcastsd .Lc5o6(%rip), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm8
    vaddpd  %ymm8, %ymm7, %ymm7       # M1
    
    # M2 = (1/3)q[i-1] + (5/6)q[i] - (1/6)q[i+1]
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm8
    vbroadcastsd .Lc5o6(%rip), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm9
    vaddpd  %ymm9, %ymm8, %ymm8
    vbroadcastsd .Lc1o6(%rip), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm9
    vsubpd  %ymm9, %ymm8, %ymm8       # M2
    
    # M3 = (11/6)q[i] - (7/6)q[i+1] + (1/3)q[i+2]
    vbroadcastsd .Lc11o6(%rip), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm9
    vbroadcastsd .Lc7o6(%rip), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm10
    vsubpd  %ymm10, %ymm9, %ymm9
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9       # M3
    
    # u- = f*(omega1-*M1 + omega2-*M2 + omega3-*M3) + (1-f)*q[i]
    vmulpd  %ymm1, %ymm4, %ymm10       # omega1-*M1 (omega1- in ymm4, M1 in ymm7)
    # Need careful: use M1,M2,M3 results
    vmulpd  %ymm7, %ymm4, %ymm10
    vmulpd  %ymm8, %ymm6, %ymm11
    vmulpd  %ymm9, %ymm14, %ymm12
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm12, %ymm10, %ymm10
    vmulpd  %ymm8, %ymm10, %ymm10      # f*sum
    vbroadcastsd .Lone(%rip), %ymm0
    vsubpd  %ymm8, %ymm0, %ymm0        # 1-f
    vmulpd  %ymm3, %ymm0, %ymm11       # (1-f)*q[i]
    vaddpd  %ymm10, %ymm11, %ymm11     # u- candidate
    
    # Check condition: (u+ - q[i])(q[i] - u-) <= 0
    vsubpd  %ymm3, %ymm10, %ymm12      # u+ - q[i]   (use old u+ in ymm10)
    vsubpd  %ymm11, %ymm3, %ymm13      # q[i] - u-
    vmulpd  %ymm12, %ymm13, %ymm12
    vxorpd  %ymm13, %ymm13, %ymm13
    vcmplepd %ymm13, %ymm12, %ymm12    # <= 0
    
    # If condition true, set both to q[i]
    vblendvpd %ymm12, %ymm3, %ymm10, %ymm10   # u+ = q[i] if true
    vblendvpd %ymm12, %ymm3, %ymm11, %ymm11   # u- = q[i] if true
    
    # Clamp density (first 8 bytes of each 56-byte group) and pressure (5th 8 bytes)
    # Actually we vectorized all 7 doubles, so we need to handle first and fifth separately
    # But it's easier to do scalar operations for these two after we write.
    
    # Write results to qm and qp
    movq    -40(%rbp), %rax
    imulq   $8, %rax
    leaq    (%r12,%rax), %rbx         # qm + 7*i*8
    
    # Store all 7 doubles from ymm10 (u+) to qp
    leaq    (%r13,%rax), %rcx         # qp + 7*i*8
    vmovupd %ymm10, (%rcx)
    
    # Store ymm11 (u-) to qm
    vmovupd %ymm11, (%rbx)
    
    # Apply smalldens and smallpres clamps (scalar for 1st and 5th)
    # rho = max(smalldens, rho)
    vmovsd  -16(%rbp), %xmm0
    vmovsd  (%rbx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx)
    vmovsd  (%rcx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    
    # p = max(smallpres, p)
    vmovsd  -24(%rbp), %xmm0
    vmovsd  32(%rbx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rbx)
    vmovsd  32(%rcx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rcx)
    
    incq    %r14
    jmp     .Lloop
    
.Ldone:
    # restore registers
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
    .section .rodata
    .align 32
.Lc13:  .double 1.0833333333333333   # 13/12
.Lc14:  .double 0.25                 # 1/4
.Lc13v: .double 1.0833333333333333
.Lc1o3: .double 0.3333333333333333   # 1/3
.Lc7o6: .double 1.1666666666666667   # 7/6
.Lc11o6:.double 1.8333333333333333   # 11/6
.Lc1o6: .double 0.1666666666666667   # 1/6
.Lc5o6: .double 0.8333333333333334   # 5/6
.Lc1o6n:.double -0.1666666666666667  # -1/6
.Leps:  .double 1e-36
.Lone:  .double 1.0
.Labsmask: .octa 0x7fffffffffffffff7fffffffffffffff  # mask for abs (2 doubles)
.Lp1:   .double 0.1
.Lp2:   .double 0.6
.Lp3:   .double 0.3
.Lm1:   .double 0.3
.Lm2:   .double 0.6
.Lm3:   .double 0.1
.Lc4:   .double 4.0
.Lc3:   .double 3.0
    
    .size spark_weno, .-spark_weno
