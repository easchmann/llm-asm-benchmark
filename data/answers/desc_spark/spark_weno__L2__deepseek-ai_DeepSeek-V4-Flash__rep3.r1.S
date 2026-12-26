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
    
    # Main loop over cells
    xorl    %r14d, %r14d         # i = 0
.Lloop:
    cmpq    %r9, %r14
    jge     .Ldone
    
    # Load flat[i]
    leaq    (%r11,%r14,8), %rax
    vmovsd  (%rax), %xmm8
    vbroadcastsd %xmm8, %ymm8    # f
    
    # Compute offset i*7
    movq    %r14, %rax
    imulq   $7, %rax
    movq    %rax, -40(%rbp)      # temp i*7
    
    # Load q values: q[i-2], q[i-1], q[i], q[i+1], q[i+2] for all 7 vars
    # q[i] = q + (i+2)*7 = q + i*7 + 14
    leaq    (%r10,%rax,8), %rcx   # q + i*7*8
    # q[i-2] = q + (i)*7 = q + i*7 => offset -14 doubles
    vmovupd -112(%rcx), %ymm1     # q[i-2]
    vmovupd -56(%rcx), %ymm2      # q[i-1]
    vmovupd (%rcx), %ymm3         # q[i]
    vmovupd 56(%rcx), %ymm4       # q[i+1]
    vmovupd 112(%rcx), %ymm5      # q[i+2]
    
    # Compute smoothness indicators
    # beta1 = 13/12*(q[i-2]-2q[i-1]+q[i])^2 + 1/4*(q[i-2]-4q[i-1]+3q[i])^2
    vmovapd %ymm1, %ymm9
    vsubpd  %ymm2, %ymm9, %ymm9
    vsubpd  %ymm2, %ymm9, %ymm9    # q[i-2]-2q[i-1]
    vaddpd  %ymm3, %ymm9, %ymm9    # q[i-2]-2q[i-1]+q[i]
    vmulpd  %ymm9, %ymm9, %ymm9
    vbroadcastsd .Lc13(%rip), %ymm0
    vmulpd  %ymm0, %ymm9, %ymm9
    
    vmovapd %ymm1, %ymm10
    vbroadcastsd .Lc4(%rip), %ymm0
    vmulpd  %ymm0, %ymm2, %ymm0
    vsubpd  %ymm0, %ymm10, %ymm10
    vbroadcastsd .Lc3(%rip), %ymm0
    vmulpd  %ymm0, %ymm3, %ymm0
    vaddpd  %ymm0, %ymm10, %ymm10   # q[i-2]-4q[i-1]+3q[i]
    vmulpd  %ymm10, %ymm10, %ymm10
    vbroadcastsd .Lc14(%rip), %ymm0
    vmulpd  %ymm0, %ymm10, %ymm10
    vaddpd  %ymm9, %ymm10, %ymm9    # beta1
    
    # beta2 = 13/12*(q[i-1]-2q[i]+q[i+1])^2 + 1/4*(q[i-1]-q[i+1])^2
    vmovapd %ymm2, %ymm10
    vsubpd  %ymm3, %ymm10, %ymm10
    vsubpd  %ymm3, %ymm10, %ymm10
    vaddpd  %ymm4, %ymm10, %ymm10
    vmulpd  %ymm10, %ymm10, %ymm10
    vbroadcastsd .Lc13(%rip), %ymm0
    vmulpd  %ymm0, %ymm10, %ymm10
    
    vmovapd %ymm2, %ymm11
    vsubpd  %ymm4, %ymm11, %ymm11
    vmulpd  %ymm11, %ymm11, %ymm11
    vbroadcastsd .Lc14(%rip), %ymm0
    vmulpd  %ymm0, %ymm11, %ymm11
    vaddpd  %ymm10, %ymm11, %ymm10  # beta2
    
    # beta3 = 13/12*(q[i]-2q[i+1]+q[i+2])^2 + 1/4*(3q[i]-4q[i+1]+q[i+2])^2
    vmovapd %ymm3, %ymm11
    vsubpd  %ymm4, %ymm11, %ymm11
    vsubpd  %ymm4, %ymm11, %ymm11
    vaddpd  %ymm5, %ymm11, %ymm11
    vmulpd  %ymm11, %ymm11, %ymm11
    vbroadcastsd .Lc13(%rip), %ymm0
    vmulpd  %ymm0, %ymm11, %ymm11
    
    vbroadcastsd .Lc3(%rip), %ymm0
    vmulpd  %ymm0, %ymm3, %ymm12
    vbroadcastsd .Lc4(%rip), %ymm0
    vmulpd  %ymm0, %ymm4, %ymm0
    vsubpd  %ymm0, %ymm12, %ymm12
    vaddpd  %ymm5, %ymm12, %ymm12
    vmulpd  %ymm12, %ymm12, %ymm12
    vbroadcastsd .Lc14(%rip), %ymm0
    vmulpd  %ymm0, %ymm12, %ymm12
    vaddpd  %ymm11, %ymm12, %ymm12  # beta3
    
    # tau5 = |beta1 - beta3|
    vsubpd  %ymm12, %ymm9, %ymm0
    vandpd  .Labsmask(%rip), %ymm0, %ymm0
    
    # Right face (plus) weights
    vbroadcastsd .Leps(%rip), %ymm7
    vbroadcastsd .Lone(%rip), %ymm6
    
    # alpha1+ = 0.1*(1 + tau/(beta1+eps))
    vaddpd  %ymm7, %ymm9, %ymm4
    vdivpd  %ymm4, %ymm0, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vbroadcastsd .Lp1(%rip), %ymm0
    vmulpd  %ymm0, %ymm4, %ymm4
    
    # alpha2+ = 0.6*(1 + tau/(beta2+eps))
    vaddpd  %ymm7, %ymm10, %ymm14
    vdivpd  %ymm14, %ymm0, %ymm14
    vaddpd  %ymm6, %ymm14, %ymm14
    vbroadcastsd .Lp2(%rip), %ymm0
    vmulpd  %ymm0, %ymm14, %ymm14
    
    # alpha3+ = 0.3*(1 + tau/(beta3+eps))
    vaddpd  %ymm7, %ymm12, %ymm15
    vdivpd  %ymm15, %ymm0, %ymm15
    vaddpd  %ymm6, %ymm15, %ymm15
    vbroadcastsd .Lp3(%rip), %ymm0
    vmulpd  %ymm0, %ymm15, %ymm15
    
    # sum+ 
    vaddpd  %ymm4, %ymm14, %ymm2
    vaddpd  %ymm15, %ymm2, %ymm2
    
    # omega1+, omega2+, omega3+
    vdivpd  %ymm2, %ymm4, %ymm4
    vdivpd  %ymm2, %ymm14, %ymm14
    vdivpd  %ymm2, %ymm15, %ymm15
    
    # Candidates for right face
    # P1 = (1/3)q[i-2] - (7/6)q[i-1] + (11/6)q[i]
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm1
    vbroadcastsd .Lc7o6(%rip), %ymm0
    vmulpd  %ymm0, %ymm2, %ymm0
    vsubpd  %ymm0, %ymm1, %ymm1
    vbroadcastsd .Lc11o6(%rip), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1    # P1
    
    # P2 = -(1/6)q[i-1] + (5/6)q[i] + (1/3)q[i+1]
    vbroadcastsd .Lc1o6n(%rip), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm2
    vbroadcastsd .Lc5o6(%rip), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2    # P2
    
    # P3 = (1/3)q[i] + (5/6)q[i+1] - (1/6)q[i+2]
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm3
    vbroadcastsd .Lc5o6(%rip), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    vbroadcastsd .Lc1o6(%rip), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vsubpd  %ymm0, %ymm3, %ymm3    # P3
    
    # u+ = f*(omega1+*P1 + omega2+*P2 + omega3+*P3) + (1-f)*q[i]
    # Reload q[i] since we destroyed ymm3
    movq    -40(%rbp), %rax
    leaq    (%r10,%rax,8), %rcx
    vmovupd (%rcx), %ymm3
    
    vmulpd  %ymm1, %ymm4, %ymm1
    vmulpd  %ymm2, %ymm14, %ymm14
    vaddpd  %ymm1, %ymm14, %ymm1
    vmulpd  %ymm3, %ymm15, %ymm15
    vaddpd  %ymm1, %ymm15, %ymm1    # sum omega_k*P_k
    vmulpd  %ymm8, %ymm1, %ymm1    # f*sum
    
    vbroadcastsd .Lone(%rip), %ymm0
    vsubpd  %ymm8, %ymm0, %ymm0    # 1-f
    vmulpd  %ymm3, %ymm0, %ymm0    # (1-f)*q[i]
    vaddpd  %ymm1, %ymm0, %ymm0    # u+ candidate in ymm0
    
    # Left face (minus) weights
    vbroadcastsd .Leps(%rip), %ymm7
    vbroadcastsd .Lone(%rip), %ymm6
    
    # Recompute alphas for minus
    vaddpd  %ymm7, %ymm9, %ymm4
    vdivpd  %ymm4, %ymm0, %ymm4    # tau/(beta1+eps) (using ymm0 temp)
    vaddpd  %ymm6, %ymm4, %ymm4
    vbroadcastsd .Lm1(%rip), %ymm1
    vmulpd  %ymm1, %ymm4, %ymm4    # alpha1-
    
    vaddpd  %ymm7, %ymm10, %ymm14
    vdivpd  %ymm14, %ymm0, %ymm14
    vaddpd  %ymm6, %ymm14, %ymm14
    vbroadcastsd .Lm2(%rip), %ymm1
    vmulpd  %ymm1, %ymm14, %ymm14  # alpha2-
    
    vaddpd  %ymm7, %ymm12, %ymm15
    vdivpd  %ymm15, %ymm0, %ymm15
    vaddpd  %ymm6, %ymm15, %ymm15
    vbroadcastsd .Lm3(%rip), %ymm1
    vmulpd  %ymm1, %ymm15, %ymm15  # alpha3-
    
    vaddpd  %ymm4, %ymm14, %ymm2
    vaddpd  %ymm15, %ymm2, %ymm2   # sum-
    
    vdivpd  %ymm2, %ymm4, %ymm4    # omega1-
    vdivpd  %ymm2, %ymm14, %ymm14  # omega2-
    vdivpd  %ymm2, %ymm15, %ymm15  # omega3-
    
    # Candidates for left face
    # Reload q's
    movq    -40(%rbp), %rax
    leaq    (%r10,%rax,8), %rcx
    vmovupd -112(%rcx), %ymm1     # q[i-2]
    vmovupd -56(%rcx), %ymm2      # q[i-1]
    vmovupd (%rcx), %ymm3         # q[i]
    vmovupd 56(%rcx), %ymm4       # q[i+1]
    vmovupd 112(%rcx), %ymm5      # q[i+2]
    
    # M1 = -(1/6)q[i-2] + (5/6)q[i-1] + (1/3)q[i]
    vbroadcastsd .Lc1o6n(%rip), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm1
    vbroadcastsd .Lc5o6(%rip), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1    # M1
    
    # M2 = (1/3)q[i-1] + (5/6)q[i] - (1/6)q[i+1]
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm2
    vbroadcastsd .Lc5o6(%rip), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2
    vbroadcastsd .Lc1o6(%rip), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vsubpd  %ymm0, %ymm2, %ymm2    # M2
    
    # M3 = (11/6)q[i] - (7/6)q[i+1] + (1/3)q[i+2]
    vbroadcastsd .Lc11o6(%rip), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm3
    vbroadcastsd .Lc7o6(%rip), %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vsubpd  %ymm0, %ymm3, %ymm3
    vbroadcastsd .Lc1o3(%rip), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3    # M3
    
    # u- = f*(omega1-*M1 + omega2-*M2 + omega3-*M3) + (1-f)*q[i]
    vmulpd  %ymm1, %ymm4, %ymm1
    vmulpd  %ymm2, %ymm14, %ymm14
    vaddpd  %ymm1, %ymm14, %ymm1
    vmulpd  %ymm3, %ymm15, %ymm15
    vaddpd  %ymm1, %ymm15, %ymm1    # sum omega_k-*M_k
    vmulpd  %ymm8, %ymm1, %ymm1    # f*sum
    
    vbroadcastsd .Lone(%rip), %ymm6
    vsubpd  %ymm8, %ymm6, %ymm6    # 1-f
    vmulpd  %ymm3, %ymm6, %ymm3    # (1-f)*q[i]
    vaddpd  %ymm1, %ymm3, %ymm3    # u- candidate in ymm3
    
    # Reload q[i] for comparison
    movq    -40(%rbp), %rax
    leaq    (%r10,%rax,8), %rcx
    vmovupd (%rcx), %ymm5          # q[i]
    
    # Check condition: (u+ - q[i])(q[i] - u-) <= 0
    vsubpd  %ymm5, %ymm0, %ymm1    # u+ - q[i]  (ymm0 has u+)
    vsubpd  %ymm3, %ymm5, %ymm2    # q[i] - u-
    vmulpd  %ymm1, %ymm2, %ymm1
    vxorpd  %ymm6, %ymm6, %ymm6
    vcmplepd %ymm6, %ymm1, %ymm1   # condition mask
    
    # If condition true, set both to q[i]
    vblendvpd %ymm1, %ymm5, %ymm0, %ymm0   # u+ = q[i] if true
    vblendvpd %ymm1, %ymm5, %ymm3, %ymm3   # u- = q[i] if true
    
    # Store results
    movq    -40(%rbp), %rax
    imulq   $8, %rax
    leaq    (%r12,%rax), %rbx         # qm + 7*i*8
    leaq    (%r13,%rax), %rcx         # qp + 7*i*8
    
    vmovupd %ymm0, (%rcx)            # qp
    vmovupd %ymm3, (%rbx)            # qm
    
    # Clamp density (index 0) and pressure (index 4)
    vmovsd  -16(%rbp), %xmm0         # smalldens
    vmovsd  (%rbx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbx)
    vmovsd  (%rcx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx)
    
    vmovsd  -24(%rbp), %xmm0         # smallpres
    vmovsd  32(%rbx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rbx)
    vmovsd  32(%rcx), %xmm1
    vmaxsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 32(%rcx)
    
    incq    %r14
    jmp     .Lloop
    
.Ldone:
    addq    $128, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.size spark_weno, .-spark_weno

.section .rodata
.align 32
.Lc13:  .double 1.0833333333333333
.Lc14:  .double 0.25
.Lc1o3: .double 0.3333333333333333
.Lc7o6: .double 1.1666666666666667
.Lc11o6:.double 1.8333333333333333
.Lc1o6: .double 0.1666666666666667
.Lc5o6: .double 0.8333333333333334
.Lc1o6n:.double -0.1666666666666667
.Leps:  .double 1e-36
.Lone:  .double 1.0
.Labsmask: .octa 0x7fffffffffffffff7fffffffffffffff
.Lp1:   .double 0.1
.Lp2:   .double 0.6
.Lp3:   .double 0.3
.Lm1:   .double 0.3
.Lm2:   .double 0.6
.Lm3:   .double 0.1
.Lc4:   .double 4.0
.Lc3:   .double 3.0
