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

    # Save arguments (n, q, flat, qm, qp)
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movq    %rdx, -24(%rbp)     # flat
    movq    %rcx, -32(%rbp)     # qm
    movq    %r8,  -40(%rbp)     # qp

    # Save scalar parameters
    vmovsd  %xmm0, -48(%rbp)    # smalldens
    vmovsd  %xmm1, -56(%rbp)    # smallpres

    # Main loop over i
    xorl    %r14d, %r14d        # i = 0
.Lloop:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r14
    jge     .Ldone

    # Load flat[i] into ymm8
    movq    -24(%rbp), %rax
    leaq    (%rax,%r14,8), %rax
    vmovsd  (%rax), %xmm8
    vbroadcastsd %xmm8, %ymm8

    # Base address of q[i] (7 doubles per cell)
    movq    %r14, %rax
    imulq   $7, %rax
    movq    %rax, -64(%rbp)     # i*7 (store for later)
    movq    -16(%rbp), %rcx
    leaq    (%rcx,%rax,8), %rcx # rcx = &q[i]

    # Load 5 consecutive cells (each 7 doubles)
    vmovupd -112(%rcx), %ymm1   # q[i-2]
    vmovupd -56(%rcx),  %ymm2   # q[i-1]
    vmovupd (%rcx),     %ymm3   # q[i]
    vmovupd 56(%rcx),   %ymm4   # q[i+1]
    vmovupd 112(%rcx),  %ymm5   # q[i+2]

    # ---------- Compute betas ----------
    # beta1 = 13/12*(q[i-2]-2q[i-1]+q[i])^2 + 1/4*(q[i-2]-4q[i-1]+3q[i])^2
    vmovapd %ymm1, %ymm9
    vsubpd  %ymm2, %ymm9, %ymm9
    vsubpd  %ymm2, %ymm9, %ymm9
    vaddpd  %ymm3, %ymm9, %ymm9
    vmulpd  %ymm9, %ymm9, %ymm9
    vbroadcastsd .Lc13(%rip), %ymm0
    vmulpd  %ymm0, %ymm9, %ymm9

    vmovapd %ymm1, %ymm10
    vbroadcastsd .Lc4(%rip), %ymm0
    vmulpd  %ymm0, %ymm2, %ymm0
    vsubpd  %ymm0, %ymm10, %ymm10
    vbroadcastsd .Lc3(%rip), %ymm0
    vmulpd  %ymm0, %ymm3, %ymm0
    vaddpd  %ymm0, %ymm10, %ymm10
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

    # ---------- Right face (plus) ----------
    vbroadcastsd .Leps(%rip), %ymm7
    vbroadcastsd .Lone(%rip), %ymm6

    # alpha1+ = 0.1*(1 + tau/(beta1+eps))
    vaddpd  %ymm7, %ymm9, %ymm13
    vdivpd  %ymm13, %ymm0, %ymm13
    vaddpd  %ymm6, %ymm13, %ymm13
    vbroadcastsd .Lp1(%rip), %ymm15
    vmulpd  %ymm15, %ymm13, %ymm13

    # alpha2+ = 0.6*(1 + tau/(beta2+eps))
    vaddpd  %ymm7, %ymm10, %ymm14
    vdivpd  %ymm14, %ymm0, %ymm14
    vaddpd  %ymm6, %ymm14, %ymm14
    vbroadcastsd .Lp2(%rip), %ymm15
    vmulpd  %ymm15, %ymm14, %ymm14

    # alpha3+ = 0.3*(1 + tau/(beta3+eps))
    vaddpd  %ymm7, %ymm12, %ymm15
    vdivpd  %ymm15, %ymm0, %ymm15
    vaddpd  %ymm6, %ymm15, %ymm15
    vbroadcastsd .Lp3(%rip), %ymm7
    vmulpd  %ymm7, %ymm15, %ymm15

    # sum+ = alpha1+ + alpha2+ + alpha3+
    vaddpd  %ymm13, %ymm14, %ymm7
    vaddpd  %ymm15, %ymm7, %ymm7

    # omega+
    vdivpd  %ymm7, %ymm13, %ymm13
    vdivpd  %ymm7, %ymm14, %ymm14
    vdivpd  %ymm7, %ymm15, %ymm15

    # P1 = (1/3)q[i-2] - (7/6)q[i-1] + (11/6)q[i]
    vbroadcastsd .Lc1o3(%rip), %ymm7
    vmulpd  %ymm1, %ymm7, %ymm1
    vbroadcastsd .Lc7o6(%rip), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm7
    vsubpd  %ymm7, %ymm1, %ymm1
    vbroadcastsd .Lc11o6(%rip), %ymm7
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1    # P1

    # P2 = -(1/6)q[i-1] + (5/6)q[i] + (1/3)q[i+1]
    vbroadcastsd .Lc1o6n(%rip), %ymm7
    vmulpd  %ymm2, %ymm7, %ymm2
    vbroadcastsd .Lc5o6(%rip), %ymm7
    vmulpd  %ymm3, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vbroadcastsd .Lc1o3(%rip), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2    # P2

    # P3 = (1/3)q[i] + (5/6)q[i+1] - (1/6)q[i+2]
    vbroadcastsd .Lc1o3(%rip), %ymm7
    vmulpd  %ymm3, %ymm7, %ymm3
    vbroadcastsd .Lc5o6(%rip), %ymm7
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3
    vbroadcastsd .Lc1o6(%rip), %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7
    vsubpd  %ymm7, %ymm3, %ymm3    # P3

    # u+ = f*(omega1*P1 + omega2*P2 + omega3*P3) + (1-f)*q[i]
    vmulpd  %ymm1, %ymm13, %ymm1
    vmulpd  %ymm2, %ymm14, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmulpd  %ymm3, %ymm15, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm1    # weighted sum

    vmulpd  %ymm8, %ymm1, %ymm1    # f * sum
    vsubpd  %ymm8, %ymm6, %ymm6    # (1-f)
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2    # (1-f)*q[i]
    vaddpd  %ymm1, %ymm2, %ymm1    # u+ in ymm1

    # Save u+ on stack for later
    vmovupd %ymm1, -128(%rbp)

    # ---------- Left face (minus) ----------
    # Alpha- weights (same tau, beta, eps)
    vbroadcastsd .Leps(%rip), %ymm7
    vbroadcastsd .Lone(%rip), %ymm6

    # alpha1- = 0.3*(1 + tau/(beta1+eps))
    vaddpd  %ymm7, %ymm9, %ymm13
    vdivpd  %ymm13, %ymm0, %ymm13
    vaddpd  %ymm6, %ymm13, %ymm13
    vbroadcastsd .Lm1(%rip), %ymm15
    vmulpd  %ymm15, %ymm13, %ymm13

    # alpha2- = 0.6*(1 + tau/(beta2+eps))
    vaddpd  %ymm7, %ymm10, %ymm14
    vdivpd  %ymm14, %ymm0, %ymm14
    vaddpd  %ymm6, %ymm14, %ymm14
    vbroadcastsd .Lm2(%rip), %ymm15
    vmulpd  %ymm15, %ymm14, %ymm14

    # alpha3- = 0.1*(1 + tau/(beta3+eps))
    vaddpd  %ymm7, %ymm12, %ymm15
    vdivpd  %ymm15, %ymm0, %ymm15
    vaddpd  %ymm6, %ymm15, %ymm15
    vbroadcastsd .Lm3(%rip), %ymm7
    vmulpd  %ymm7, %ymm15, %ymm15

    # sum-
    vaddpd  %ymm13, %ymm14, %ymm7
    vaddpd  %ymm15, %ymm7, %ymm7

    # omega-
    vdivpd  %ymm7, %ymm13, %ymm13
    vdivpd  %ymm7, %ymm14, %ymm14
    vdivpd  %ymm7, %ymm15, %ymm15

    # M1 = -(1/6)q[i-2] + (5/6)q[i-1] + (1/3)q[i]
    vbroadcastsd .Lc1o6n(%rip), %ymm7
    vmulpd  -112(%rcx), %ymm7, %ymm1
    vbroadcastsd .Lc5o6(%rip), %ymm7
    vmulpd  -56(%rcx), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1
    vbroadcastsd .Lc1o3(%rip), %ymm7
    vmulpd  (%rcx), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm1, %ymm1    # M1

    # M2 = (1/3)q[i-1] + (5/6)q[i] - (1/6)q[i+1]
    vbroadcastsd .Lc1o3(%rip), %ymm7
    vmulpd  -56(%rcx), %ymm7, %ymm2
    vbroadcastsd .Lc5o6(%rip), %ymm7
    vmulpd  (%rcx), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm2
    vbroadcastsd .Lc1o6(%rip), %ymm7
    vmulpd  56(%rcx), %ymm7, %ymm7
    vsubpd  %ymm7, %ymm2, %ymm2    # M2

    # M3 = (11/6)q[i] - (7/6)q[i+1] + (1/3)q[i+2]
    vbroadcastsd .Lc11o6(%rip), %ymm7
    vmulpd  (%rcx), %ymm7, %ymm3
    vbroadcastsd .Lc7o6(%rip), %ymm7
    vmulpd  56(%rcx), %ymm7, %ymm7
    vsubpd  %ymm7, %ymm3, %ymm3
    vbroadcastsd .Lc1o3(%rip), %ymm7
    vmulpd  112(%rcx), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3    # M3

    # u- = f*(omega1*M1 + omega2*M2 + omega3*M3) + (1-f)*q[i]
    vmulpd  %ymm1, %ymm13, %ymm1
    vmulpd  %ymm2, %ymm14, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1
    vmulpd  %ymm3, %ymm15, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm1    # weighted sum

    vmulpd  %ymm8, %ymm1, %ymm1    # f*sum
    vbroadcastsd .Lone(%rip), %ymm6
    vsubpd  %ymm8, %ymm6, %ymm6    # (1-f)
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm1    # u- in ymm1

    # ---------- Condition (u+ - q)(q - u-) <= 0 -> both = q ----------
    vmovupd -128(%rbp), %ymm3     # u+
    vmovupd (%rcx), %ymm2         # q[i]

    vsubpd  %ymm2, %ymm3, %ymm4   # u+ - q
    vsubpd  %ymm1, %ymm2, %ymm5   # q - u-
    vmulpd  %ymm4, %ymm5, %ymm4   # product

    vxorpd  %ymm5, %ymm5, %ymm5
    vcmplepd %ymm5, %ymm4, %ymm4  # mask for <= 0

    # Select: if condition true, set both to q[i]; else keep computed
    vblendvpd %ymm4, %ymm2, %ymm3, %ymm3  # u+ final
    vblendvpd %ymm4, %ymm2, %ymm1, %ymm1  # u- final

    # ---------- Clamp rho >= smalldens and p >= smallpres ----------
    vmovsd  -48(%rbp), %xmm4     # smalldens
    vbroadcastsd %xmm4, %ymm4

    vbroadcastsd .Lzero(%rip), %ymm6
    # rho is index 0, pressure index 4
    # Create mask for rho and pressure positions (but easier: clamp all 7 then use only rho/p? Actually spec says rho and p only)
    # We'll do: min with max(smalldens, rho) for index 0, max(smallpres, p) for index 4
    # Use blending.

    # Make masks: element 0 and 4 set to 1, others 0
    vmovapd .Lmask_rho_p(%rip), %ymm5   # [1,0,0,0,1,0,0]
    vandpd  %ymm5, %ymm3, %ymm6        # keep rho/p of u+
    vandpd  %ymm5, %ymm1, %ymm7        # keep rho/p of u-

    # clamp rho
    vbroadcastsd -48(%rbp), %ymm4
    vmaxpd  %ymm4, %ymm6, %ymm6        # max(smalldens, rho)
    # clamp p
    vbroadcastsd -56(%rbp), %ymm4
    vmaxpd  %ymm4, %ymm6, %ymm6        # max(smallpres, p)?? Wait need separate for rho and p

    # Actually correct clamp for u+ and u-:
    # For rho (index 0): max(smalldens, val)
    # For p (index 4): max(smallpres, val)
    # We'll do two separate blends.

    # Clamp u+ rho
    vmovapd %ymm3, %ymm4
    vbroadcastsd -48(%rbp), %ymm5
    vmaxpd  %ymm5, %ymm4, %ymm4   # max for element 0 only affects all, but we'll blend
    # Actually simpler: clamp all elements to max(smalldens) for rho, and then clamp all to max(smallpres) for p, but that would over-clamp.
    # Better: use blendv with mask for index 0 and 4.

    # For u+:
    vmovapd %ymm3, %ymm4
    vbroadcastsd -48(%rbp), %ymm5
    vmaxpd  %ymm5, %ymm4, %ymm4   # clamp rho (index 0) and also others (over-clamped)
    vbroadcastsd -56(%rbp), %ymm5
    vmaxpd  %ymm5, %ymm4, %ymm4   # now clamp p too, but rho might get over-clamped to smallpres if smallpres>rho? Actually only index 4 matters.

    # Use mask: element 0 and 4 are clamped, others keep original
    # Build mask vector: [1,0,0,0,1,0,0] (double)
    vmovapd .Lmask_rho_p(%rip), %ymm5
    vandpd  %ymm5, %ymm4, %ymm4   # clamped values for rho,p
    vandnpd %ymm5, %ymm3, %ymm6   # original values for others (negated mask)
    vorpd   %ymm4, %ymm6, %ymm3   # combine

    # For u-:
    vmovapd %ymm1, %ymm4
    vbroadcastsd -48(%rbp), %ymm5
    vmaxpd  %ymm5, %ymm4, %ymm4
    vbroadcastsd -56(%rbp), %ymm5
    vmaxpd  %ymm5, %ymm4, %ymm4
    vandpd  %ymm5, %ymm4, %ymm4
    vandnpd %ymm5, %ymm1, %ymm6
    vorpd   %ymm4, %ymm6, %ymm1

    # ---------- Store to qp and qm ----------
    movq    -64(%rbp), %rax       # i*7
    movq    -40(%rbp), %rcx       # qp
    leaq    (%rcx,%rax,8), %rcx
    vmovupd %ymm3, (%rcx)         # qp[i]

    movq    -32(%rbp), %rcx       # qm
    leaq    (%rcx,%rax,8), %rcx
    vmovupd %ymm1, (%rcx)         # qm[i]

    # Next i
    incq    %r14
    jmp     .Lloop

.Ldone:
    # Epilogue
    vzeroupper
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
.Lc13:  .double 13.0/12.0
.Lc14:  .double 0.25
.Lc1o3: .double 1.0/3.0
.Lc2o3: .double 2.0/3.0
.Lc1o6: .double 1.0/6.0
.Lc1o6n: .double -1.0/6.0
.Lc5o6: .double 5.0/6.0
.Lc7o6: .double 7.0/6.0
.Lc11o6:.double 11.0/6.0
.Lc3:   .double 3.0
.Lc4:   .double 4.0
.Leps:  .double 1e-36
.Lone:  .double 1.0
.Lzero: .double 0.0
.Lp1:   .double 0.1
.Lp2:   .double 0.6
.Lp3:   .double 0.3
.Lm1:   .double 0.3
.Lm2:   .double 0.6
.Lm3:   .double 0.1
.Labsmask: .octa 0x7fffffffffffffff7fffffffffffffff
.Lmask_rho_p: .double 1.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0

.end
