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
    subq    $64, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)      # n
    movq    %rsi, -16(%rbp)     # q
    movq    %rdx, -24(%rbp)     # flat
    movq    %rcx, -32(%rbp)     # qm
    movq    %r8,  -40(%rbp)     # qp
    vmovsd  %xmm0, -48(%rbp)    # smalldens
    vmovsd  %xmm1, -56(%rbp)    # smallpres

    # Main loop over i
    xorl    %r14d, %r14d        # i = 0
.Lloop:
    movq    -8(%rbp), %rax
    cmpq    %rax, %r14
    jge     .Ldone

    # Load flat[i]
    movq    -24(%rbp), %rax
    leaq    (%rax,%r14,8), %rax
    vmovsd  (%rax), %xmm8
    vbroadcastsd %xmm8, %ymm15

    # Base address
    movq    %r14, %rax
    imulq   $7, %rax
    movq    %rax, -64(%rbp)     # i*7
    movq    -16(%rbp), %rcx
    leaq    (%rcx,%rax,8), %rcx # rcx = &q[i]

    # Load 5 cells (each 7 doubles) - but we process one variable at a time
    # For each variable v in 0..6:
    xorl    %r12d, %r12d        # v = 0
.Lvar_loop:
    cmpl    $7, %r12d
    jge     .Lvar_done

    # Get q values for variable v from cells i-2 to i+2
    # Cell base: q + (j+2)*7 + v
    movq    -16(%rbp), %r8
    # q[i-2]
    leaq    (%r8,%r14,8), %rax   # i*7*8 = i*56
    leaq    (%rax,%r12,8), %rax  # + v*8
    leaq    -112(%rax), %r9      # i-2
    vmovsd  (%r9), %xmm0
    # q[i-1]
    leaq    -56(%rax), %r9
    vmovsd  (%r9), %xmm1
    # q[i]
    vmovsd  (%rax), %xmm2
    # q[i+1]
    leaq    56(%rax), %r9
    vmovsd  (%r9), %xmm3
    # q[i+2]
    leaq    112(%rax), %r9
    vmovsd  (%r9), %xmm4

    # Compute beta1
    # beta1 = 13/12*(x0-2x1+x2)^2 + 1/4*(x0-4x1+3x2)^2
    vsubsd  %xmm1, %xmm0, %xmm5   # x0-x1
    vsubsd  %xmm1, %xmm5, %xmm5   # x0-2x1
    vaddsd  %xmm2, %xmm5, %xmm5   # x0-2x1+x2
    vmulpd  %xmm5, %xmm5, %xmm5
    vmovsd  .Lc13(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5   # 13/12*(...)

    vmovsd  .Lc4(%rip), %xmm6
    vmulsd  %xmm6, %xmm1, %xmm7   # 4*x1
    vsubsd  %xmm7, %xmm0, %xmm7   # x0-4x1
    vmovsd  .Lc3(%rip), %xmm6
    vmulsd  %xmm6, %xmm2, %xmm8   # 3*x2
    vaddsd  %xmm8, %xmm7, %xmm7   # x0-4x1+3x2
    vmulpd  %xmm7, %xmm7, %xmm7
    vmovsd  .Lc14(%rip), %xmm6
    vmulsd  %xmm6, %xmm7, %xmm7
    vaddsd  %xmm5, %xmm7, %xmm5   # beta1

    # Compute beta2
    vsubsd  %xmm2, %xmm1, %xmm6   # x1-x2
    vsubsd  %xmm2, %xmm6, %xmm6   # x1-2x2
    vaddsd  %xmm3, %xmm6, %xmm6   # x1-2x2+x3
    vmulpd  %xmm6, %xmm6, %xmm6
    vmovsd  .Lc13(%rip), %xmm7
    vmulsd  %xmm7, %xmm6, %xmm6

    vsubsd  %xmm3, %xmm1, %xmm7   # x1-x3
    vmulpd  %xmm7, %xmm7, %xmm7
    vmovsd  .Lc14(%rip), %xmm8
    vmulsd  %xmm8, %xmm7, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6   # beta2

    # Compute beta3
    vsubsd  %xmm3, %xmm2, %xmm7   # x2-x3
    vsubsd  %xmm3, %xmm7, %xmm7   # x2-2x3
    vaddsd  %xmm4, %xmm7, %xmm7   # x2-2x3+x4
    vmulpd  %xmm7, %xmm7, %xmm7
    vmovsd  .Lc13(%rip), %xmm8
    vmulsd  %xmm8, %xmm7, %xmm7

    vmovsd  .Lc3(%rip), %xmm8
    vmulsd  %xmm8, %xmm2, %xmm9   # 3*x2
    vmovsd  .Lc4(%rip), %xmm8
    vmulsd  %xmm8, %xmm3, %xmm10  # 4*x3
    vsubsd  %xmm10, %xmm9, %xmm9  # 3*x2-4*x3
    vaddsd  %xmm4, %xmm9, %xmm9   # 3*x2-4*x3+x4
    vmulpd  %xmm9, %xmm9, %xmm9
    vmovsd  .Lc14(%rip), %xmm8
    vmulsd  %xmm8, %xmm9, %xmm9
    vaddsd  %xmm7, %xmm9, %xmm7   # beta3

    # tau = |beta1 - beta3|
    vmovsd  %xmm5, %xmm8
    vsubsd  %xmm7, %xmm8, %xmm8
    vandpd  .Labsmask(%rip), %xmm8, %xmm8

    # Constants
    vmovsd  .Leps(%rip), %xmm14

    # -------- Right face (plus) --------
    # alpha1+ = 0.1*(1 + tau/(beta1+eps))
    vaddsd  %xmm14, %xmm5, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vmovsd  .Lone(%rip), %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  .Lp1(%rip), %xmm11
    vmulsd  %xmm11, %xmm9, %xmm9

    # alpha2+ = 0.6*(1 + tau/(beta2+eps))
    vaddsd  %xmm14, %xmm6, %xmm10
    vdivsd  %xmm10, %xmm8, %xmm10
    vmovsd  .Lone(%rip), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  .Lp2(%rip), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm10

    # alpha3+ = 0.3*(1 + tau/(beta3+eps))
    vaddsd  %xmm14, %xmm7, %xmm11
    vdivsd  %xmm11, %xmm8, %xmm11
    vmovsd  .Lone(%rip), %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  .Lp3(%rip), %xmm12
    vmulsd  %xmm12, %xmm11, %xmm11

    # sum+
    vaddsd  %xmm9, %xmm10, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12

    # omega+
    vdivsd  %xmm12, %xmm9, %xmm9
    vdivsd  %xmm12, %xmm10, %xmm10
    vdivsd  %xmm12, %xmm11, %xmm11

    # P1 = (1/3)x0 - (7/6)x1 + (11/6)x2
    vmovsd  .Lc1o3(%rip), %xmm12
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  .Lc7o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm1, %xmm13
    vsubsd  %xmm13, %xmm0, %xmm0
    vmovsd  .Lc11o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm2, %xmm13
    vaddsd  %xmm13, %xmm0, %xmm0

    # P2 = -(1/6)x1 + (5/6)x2 + (1/3)x3
    vmovsd  .Lc1o6n(%rip), %xmm12
    vmulsd  %xmm12, %xmm1, %xmm1
    vmovsd  .Lc5o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm2, %xmm13
    vaddsd  %xmm13, %xmm1, %xmm1
    vmovsd  .Lc1o3(%rip), %xmm12
    vmulsd  %xmm12, %xmm3, %xmm13
    vaddsd  %xmm13, %xmm1, %xmm1

    # P3 = (1/3)x2 + (5/6)x3 - (1/6)x4
    vmovsd  .Lc1o3(%rip), %xmm12
    vmulsd  %xmm12, %xmm2, %xmm2
    vmovsd  .Lc5o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm3, %xmm13
    vaddsd  %xmm13, %xmm2, %xmm2
    vmovsd  .Lc1o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm4, %xmm13
    vsubsd  %xmm13, %xmm2, %xmm2

    # u+ = f*(omega1*P1 + omega2*P2 + omega3*P3) + (1-f)*x2
    vmulsd  %xmm9, %xmm0, %xmm0
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # f*sum
    vmovsd  .Lone(%rip), %xmm13
    vsubsd  %xmm15, %xmm13, %xmm13 # 1-f
    # reload q[i] for this variable
    movq    -16(%rbp), %r8
    leaq    (%r8,%r14,8), %rax
    leaq    (%rax,%r12,8), %rax
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm0    # u+ in xmm0

    # Save u+ temporarily on stack
    vmovsd  %xmm0, 32(%rsp)

    # -------- Left face (minus) --------
    # alpha1- = 0.3*(1 + tau/(beta1+eps))
    vaddsd  %xmm14, %xmm5, %xmm9
    vdivsd  %xmm9, %xmm8, %xmm9
    vmovsd  .Lone(%rip), %xmm10
    vaddsd  %xmm10, %xmm9, %xmm9
    vmovsd  .Lm1(%rip), %xmm11
    vmulsd  %xmm11, %xmm9, %xmm9

    # alpha2- = 0.6*(1 + tau/(beta2+eps))
    vaddsd  %xmm14, %xmm6, %xmm10
    vdivsd  %xmm10, %xmm8, %xmm10
    vmovsd  .Lone(%rip), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  .Lm2(%rip), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm10

    # alpha3- = 0.1*(1 + tau/(beta3+eps))
    vaddsd  %xmm14, %xmm7, %xmm11
    vdivsd  %xmm11, %xmm8, %xmm11
    vmovsd  .Lone(%rip), %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vmovsd  .Lm3(%rip), %xmm12
    vmulsd  %xmm12, %xmm11, %xmm11

    # sum-
    vaddsd  %xmm9, %xmm10, %xmm12
    vaddsd  %xmm11, %xmm12, %xmm12

    # omega-
    vdivsd  %xmm12, %xmm9, %xmm9
    vdivsd  %xmm12, %xmm10, %xmm10
    vdivsd  %xmm12, %xmm11, %xmm11

    # Reload original q values (they were overwritten)
    movq    -16(%rbp), %r8
    leaq    (%r8,%r14,8), %rax
    leaq    (%rax,%r12,8), %rax
    vmovsd  -112(%rax), %xmm0   # q[i-2]
    vmovsd  -56(%rax), %xmm1    # q[i-1]
    vmovsd  (%rax), %xmm2       # q[i]
    vmovsd  56(%rax), %xmm3     # q[i+1]
    vmovsd  112(%rax), %xmm4    # q[i+2]

    # M1 = -(1/6)x0 + (5/6)x1 + (1/3)x2
    vmovsd  .Lc1o6n(%rip), %xmm12
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  .Lc5o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm1, %xmm13
    vaddsd  %xmm13, %xmm0, %xmm0
    vmovsd  .Lc1o3(%rip), %xmm12
    vmulsd  %xmm12, %xmm2, %xmm13
    vaddsd  %xmm13, %xmm0, %xmm0

    # M2 = (1/3)x1 + (5/6)x2 - (1/6)x3
    vmovsd  .Lc1o3(%rip), %xmm12
    vmulsd  %xmm12, %xmm1, %xmm1
    vmovsd  .Lc5o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm2, %xmm13
    vaddsd  %xmm13, %xmm1, %xmm1
    vmovsd  .Lc1o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm3, %xmm13
    vsubsd  %xmm13, %xmm1, %xmm1

    # M3 = (11/6)x2 - (7/6)x3 + (1/3)x4
    vmovsd  .Lc11o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm2, %xmm2
    vmovsd  .Lc7o6(%rip), %xmm12
    vmulsd  %xmm12, %xmm3, %xmm13
    vsubsd  %xmm13, %xmm2, %xmm2
    vmovsd  .Lc1o3(%rip), %xmm12
    vmulsd  %xmm12, %xmm4, %xmm13
    vaddsd  %xmm13, %xmm2, %xmm2

    # u- = f*(omega1*M1 + omega2*M2 + omega3*M3) + (1-f)*x2
    vmulsd  %xmm9, %xmm0, %xmm0
    vmulsd  %xmm10, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm11, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # f*sum
    vmovsd  .Lone(%rip), %xmm13
    vsubsd  %xmm15, %xmm13, %xmm13 # 1-f
    # reload q[i]
    movq    -16(%rbp), %r8
    leaq    (%r8,%r14,8), %rax
    leaq    (%rax,%r12,8), %rax
    vmovsd  (%rax), %xmm2
    vmulsd  %xmm13, %xmm2, %xmm2
    vaddsd  %xmm0, %xmm2, %xmm0    # u- in xmm0

    # Load u+ from stack
    vmovsd  32(%rsp), %xmm1

    # Condition (u+ - q)(q - u-) <= 0 -> both = q
    vsubsd  %xmm2, %xmm1, %xmm3   # u+ - q
    vsubsd  %xmm0, %xmm2, %xmm4   # q - u-
    vmulsd  %xmm3, %xmm4, %xmm3   # product

    vxorpd  %xmm4, %xmm4, %xmm4
    vcmplesd %xmm4, %xmm3, %xmm3  # mask

    vblendvpd %xmm3, %xmm2, %xmm1, %xmm1  # u+ final
    vblendvpd %xmm3, %xmm2, %xmm0, %xmm0  # u- final

    # Clamp: if variable index == 0 (density) -> max with smalldens
    # if variable index == 4 (pressure) -> max with smallpres
    cmpl    $0, %r12d
    je      .Lclamp_density
    cmpl    $4, %r12d
    je      .Lclamp_pressure
    jmp     .Lno_clamp

.Lclamp_density:
    vmovsd  -48(%rbp), %xmm3
    vmaxsd  %xmm3, %xmm1, %xmm1
    vmaxsd  %xmm3, %xmm0, %xmm0
    jmp     .Lno_clamp

.Lclamp_pressure:
    vmovsd  -56(%rbp), %xmm3
    vmaxsd  %xmm3, %xmm1, %xmm1
    vmaxsd  %xmm3, %xmm0, %xmm0

.Lno_clamp:
    # Store results
    movq    -64(%rbp), %rax       # i*7
    movq    -40(%rbp), %rcx       # qp
    leaq    (%rcx,%rax,8), %rcx
    leaq    (%rcx,%r12,8), %rcx
    vmovsd  %xmm1, (%rcx)

    movq    -32(%rbp), %rcx       # qm
    leaq    (%rcx,%rax,8), %rcx
    leaq    (%rcx,%r12,8), %rcx
    vmovsd  %xmm0, (%rcx)

    # Next variable
    incq    %r12
    jmp     .Lvar_loop

.Lvar_done:
    # Next i
    incq    %r14
    jmp     .Lloop

.Ldone:
    vzeroupper
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 16
.Lc13:  .double 1.0833333333333333
.Lc14:  .double 0.25
.Lc1o3: .double 0.3333333333333333
.Lc1o6: .double 0.1666666666666667
.Lc1o6n: .double -0.1666666666666667
.Lc5o6: .double 0.8333333333333334
.Lc7o6: .double 1.1666666666666667
.Lc11o6:.double 1.8333333333333333
.Lc3:   .double 3.0
.Lc4:   .double 4.0
.Leps:  .double 1e-36
.Lone:  .double 1.0
.Lp1:   .double 0.1
.Lp2:   .double 0.6
.Lp3:   .double 0.3
.Lm1:   .double 0.3
.Lm2:   .double 0.6
.Lm3:   .double 0.1
.Labsmask: .octa 0x7fffffffffffffff7fffffffffffffff

.end
