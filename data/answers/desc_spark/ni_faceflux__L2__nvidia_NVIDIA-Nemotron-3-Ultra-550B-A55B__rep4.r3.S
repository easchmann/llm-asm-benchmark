.section .rodata
.align 32
// Constants
const_eta:        .double 1e-99
const_0p85:       .double 0.85
const_0p75:       .double 0.75
const_0p25:       .double 0.25
const_0p1:        .double 0.1
const_0p5:        .double 0.5
const_1:          .double 1.0
const_0:          .double 0.0
const_1_3:        .double 0.33333333333333331483
const_7_6:        .double 1.16666666666666674068
const_11_6:       .double 1.83333333333333325932
const_1_6:        .double 0.16666666666666665741
const_5_6:        .double 0.83333333333333337034
const_13_12:      .double 1.08333333333333325932
const_1_4:        .double 0.25
const_1e_36:      .double 1e-36
const_gplus1:     .double 0.1
const_gplus2:     .double 0.6
const_gplus3:     .double 0.3
const_gminus1:    .double 0.3
const_gminus2:    .double 0.6
const_gminus3:    .double 0.1
const_2:          .double 2.0
const_3:          .double 3.0
const_4:          .double 4.0
abs_mask:         .quad 0x7fffffffffffffff

.section .text
.align 16
.globl ni_faceflux
.type ni_faceflux, @function
ni_faceflux:
    // Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments:
    // RDI = n, RSI = q, RDX = shock, RCX = hybrid
    // XMM0 = tiny, XMM1 = smalldens, XMM2 = smallpres, XMM3 = cvisc
    // R8 = flux
    movq    %rdi, %r13        // n
    movq    %rsi, %r14        // q base
    movq    %rdx, %r15        // shock base
    movq    %rcx, %r12        // hybrid (0/1)
    movq    %r8,  %rbx        // flux base

    // Save double arguments on stack
    subq    $3072, %rsp       // large stack frame, aligned to 16
    movsd   %xmm0, -16(%rbp)  // tiny
    movsd   %xmm1, -24(%rbp)  // smalldens
    movsd   %xmm2, -32(%rbp)  // smallpres
    movsd   %xmm3, -40(%rbp)  // cvisc
    movq    %r12, -48(%rbp)   // hybrid

    // Load abs_mask into XMM15 for absolute value
    movsd   abs_mask(%rip), %xmm15

    // Main loop over faces f = 0 .. n
    xorl    %edi, %edi        // f = 0

.face_loop:
    cmpq    %r13, %rdi
    jg      .face_loop_end

    // Cell indices: A = f-1, B = f
    movq    %rdi, %rax
    decq    %rax              // A in RAX
    movq    %rdi, %rcx        // B in RCX

    // Load unreconstructed primitives for cell A and B (for viscosity later)
    // Cell base = q + 56*(cell+3) = q + 168 + cell*56
    leaq    168(%r14,%rax,8), %rdx   // base A
    leaq    168(%r14,%rcx,8), %rsi   // base B
    // Store 7 doubles each at stack offsets
    movapd  (%rdx), %xmm0
    movapd  16(%rdx), %xmm1
    movapd  32(%rdx), %xmm2
    movsd   48(%rdx), %xmm3
    movapd  %xmm0, -560(%rbp)
    movapd  %xmm1, -544(%rbp)
    movapd  %xmm2, -528(%rbp)
    movsd   %xmm3, -520(%rbp)
    movapd  (%rsi), %xmm0
    movapd  16(%rsi), %xmm1
    movapd  32(%rsi), %xmm2
    movsd   48(%rsi), %xmm3
    movapd  %xmm0, -496(%rbp)
    movapd  %xmm1, -480(%rbp)
    movapd  %xmm2, -464(%rbp)
    movsd   %xmm3, -456(%rbp)

    // Compute flattening parameter f_A for cell A
    // Need pressures and u-velocities for cells A-2..A+2
    // Compute base pointers for A-2, A-1, A, A+1, A+2
    movq    %rax, %rdx
    subq    $2, %rdx
    leaq    168(%r14,%rdx,8), %rdx
    movq    %rdx, -720(%rbp)
    movq    %rax, %rdx
    decq    %rdx
    leaq    168(%r14,%rdx,8), %rdx
    movq    %rdx, -712(%rbp)
    leaq    168(%r14,%rax,8), %rdx
    movq    %rdx, -704(%rbp)
    movq    %rax, %rdx
    incq    %rdx
    leaq    168(%r14,%rdx,8), %rdx
    movq    %rdx, -696(%rbp)
    movq    %rax, %rdx
    addq    $2, %rdx
    leaq    168(%r14,%rdx,8), %rdx
    movq    %rdx, -688(%rbp)

    // Load pressures (var 4, offset 32) for A-2..A+2
    movsd   32(-720(%rbp)), %xmm0   // p_A-2
    movsd   32(-712(%rbp)), %xmm1   // p_A-1
    movsd   32(-704(%rbp)), %xmm2   // p_A
    movsd   32(-696(%rbp)), %xmm3   // p_A+1
    movsd   32(-688(%rbp)), %xmm4   // p_A+2

    // Delta_p = |p_A+1 - p_A-1|
    movsd   %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    andpd   %xmm15, %xmm5           // absolute value
    movsd   %xmm5, -248(%rbp)       // Delta_p_A

    // denom = max(eta, |p_A+2 - p_A-2|)
    movsd   %xmm4, %xmm5
    subsd   %xmm0, %xmm5
    andpd   %xmm15, %xmm5
    movsd   const_eta(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, -256(%rbp)       // denom_A

    // b = Delta_p / denom
    movsd   -248(%rbp), %xmm5
    divsd   -256(%rbp), %xmm5
    movsd   %xmm5, -264(%rbp)       // b_A

    // Z = Delta_p / (gamma_A * p_A)
    movsd   40(-704(%rbp)), %xmm6   // gamma_A
    mulsd   %xmm2, %xmm6            // gamma_A * p_A
    movsd   -248(%rbp), %xmm5
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -272(%rbp)       // Z_A

    // a = max(0, min(1, (0.85 - b) / 0.1))
    movsd   const_0p85(%rip), %xmm6
    subsd   -264(%rbp), %xmm6
    movsd   const_0p1(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   const_0(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    movsd   const_1(%rip), %xmm7
    minsd   %xmm7, %xmm6
    movsd   %xmm6, -280(%rbp)       // a_A

    // f_A: if u_A+1 < u_A then max(a, min(1, (0.75 - Z)/0.5)) else 1
    movsd   8(-696(%rbp)), %xmm6    // u_A+1
    movsd   8(-704(%rbp)), %xmm7    // u_A
    ucomisd %xmm7, %xmm6            // compare u_A+1 < u_A
    ja      .f_A_is_1
    movsd   const_0p75(%rip), %xmm6
    subsd   -272(%rbp), %xmm6
    movsd   const_0p5(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   const_1(%rip), %xmm7
    minsd   %xmm7, %xmm6
    movsd   -280(%rbp), %xmm7       // a_A
    maxsd   %xmm7, %xmm6
    movsd   %xmm6, -232(%rbp)       // f_A
    jmp     .f_A_done
.f_A_is_1:
    movsd   const_1(%rip), %xmm6
    movsd   %xmm6, -232(%rbp)       // f_A = 1
.f_A_done:

    // Compute f_B similarly for cell B
    // Base pointers for B-2..B+2
    movq    %rcx, %rdx
    subq    $2, %rdx
    leaq    168(%r14,%rdx,8), %rdx
    movq    %rdx, -680(%rbp)
    movq    %rcx, %rdx
    decq    %rdx
    leaq    168(%r14,%rdx,8), %rdx
    movq    %rdx, -672(%rbp)
    leaq    168(%r14,%rcx,8), %rdx
    movq    %rdx, -664(%rbp)
    movq    %rcx, %rdx
    incq    %rdx
    leaq    168(%r14,%rdx,8), %rdx
    movq    %rdx, -656(%rbp)
    movq    %rcx, %rdx
    addq    $2, %rdx
    leaq    168(%r14,%rdx,8), %rdx
    movq    %rdx, -648(%rbp)

    movsd   32(-680(%rbp)), %xmm0
    movsd   32(-672(%rbp)), %xmm1
    movsd   32(-664(%rbp)), %xmm2
    movsd   32(-656(%rbp)), %xmm3
    movsd   32(-648(%rbp)), %xmm4

    movsd   %xmm3, %xmm5
    subsd   %xmm1, %xmm5
    andpd   %xmm15, %xmm5
    movsd   %xmm5, -248(%rbp)
    movsd   %xmm4, %xmm5
    subsd   %xmm0, %xmm5
    andpd   %xmm15, %xmm5
    movsd   const_eta(%rip), %xmm6
    maxsd   %xmm6, %xmm5
    movsd   %xmm5, -256(%rbp)
    movsd   -248(%rbp), %xmm5
    divsd   -256(%rbp), %xmm5
    movsd   %xmm5, -264(%rbp)
    movsd   40(-664(%rbp)), %xmm6
    mulsd   %xmm2, %xmm6
    movsd   -248(%rbp), %xmm5
    divsd   %xmm6, %xmm5
    movsd   %xmm5, -272(%rbp)
    movsd   const_0p85(%rip), %xmm6
    subsd   -264(%rbp), %xmm6
    movsd   const_0p1(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   const_0(%rip), %xmm7
    maxsd   %xmm7, %xmm6
    movsd   const_1(%rip), %xmm7
    minsd   %xmm7, %xmm6
    movsd   %xmm6, -280(%rbp)
    movsd   8(-656(%rbp)), %xmm6
    movsd   8(-664(%rbp)), %xmm7
    ucomisd %xmm7, %xmm6
    ja      .f_B_is_1
    movsd   const_0p75(%rip), %xmm6
    subsd   -272(%rbp), %xmm6
    movsd   const_0p5(%rip), %xmm7
    divsd   %xmm7, %xmm6
    movsd   const_1(%rip), %xmm7
    minsd   %xmm7, %xmm6
    movsd   -280(%rbp), %xmm7
    maxsd   %xmm7, %xmm6
    movsd   %xmm6, -240(%rbp)
    jmp     .f_B_done
.f_B_is_1:
    movsd   const_1(%rip), %xmm6
    movsd   %xmm6, -240(%rbp)
.f_B_done:

    // Load f_A and f_B into XMM13, XMM14 for reconstruction
    movsd   -232(%rbp), %xmm13
    movsd   -240(%rbp), %xmm14

    // Reconstruction for each variable v=0..6
    // We'll store reconstructed q+_A, q-_A at -448 (7 doubles) and -384 (7 doubles)
    // q+_B, q-_B at -320 and -256
    xorq    %r8, %r8        // variable index

.recon_var_loop:
    cmpq    $7, %r8
    jge     .recon_var_loop_end

    // Offset for variable = r8 * 8
    movq    %r8, %rdx
    shlq    $3, %rdx

    // --- Cell A reconstruction ---
    // Load stencil for A: q_{A-2}..q_{A+2} for this variable
    movq    -720(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm0
    movq    -712(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm1
    movq    -704(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm2
    movq    -696(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm3
    movq    -688(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm4

    // Compute P1, P2, P3, M1, M2, M3
    // P1 = 1/3 q-2 - 7/6 q-1 + 11/6 q0
    movsd   const_1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   const_7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   const_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -800(%rbp)

    // P2 = -1/6 q-1 + 5/6 q0 + 1/3 q1
    movsd   const_1_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_3(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -792(%rbp)

    // P3 = 1/3 q0 + 5/6 q1 - 1/6 q2
    movsd   const_1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, -784(%rbp)

    // M1 = -1/6 q-2 + 5/6 q-1 + 1/3 q0
    movsd   const_1_6(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -776(%rbp)

    // M2 = 1/3 q-1 + 5/6 q0 - 1/6 q1
    movsd   const_1_3(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, -768(%rbp)

    // M3 = 11/6 q0 - 7/6 q1 + 1/3 q2
    movsd   const_11_6(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_7_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   const_1_3(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -760(%rbp)

    // Smoothness indicators beta1, beta2, beta3
    // beta1 = 13/12 (q-2 - 2q-1 + q0)^2 + 1/4 (q-2 - 4q-1 + 3q0)^2
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   const_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm6
    mulsd   const_4(%rip), %xmm6
    subsd   %xmm6, %xmm7
    movsd   const_3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   const_1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -752(%rbp)

    // beta2 = 13/12 (q-1 - 2q0 + q1)^2 + 1/4 (q-1 - q1)^2
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   const_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   const_1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -744(%rbp)

    // beta3 = 13/12 (q0 - 2q1 + q2)^2 + 1/4 (3q0 - 4q1 + q2)^2
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   const_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm7
    mulsd   const_3(%rip), %xmm7
    movsd   %xmm3, %xmm6
    mulsd   const_4(%rip), %xmm6
    subsd   %xmm6, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   const_1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -736(%rbp)

    // tau5 = |beta1 - beta3|
    movsd   -752(%rbp), %xmm5
    subsd   -736(%rbp), %xmm5
    andpd   %xmm15, %xmm5
    movsd   %xmm5, -728(%rbp)

    // alpha+_k = g+_k * (1 + tau5/(beta_k + 1e-36))
    // k=1
    movsd   -752(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gplus1(%rip), %xmm6
    movsd   %xmm6, -720(%rbp)
    // k=2
    movsd   -744(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gplus2(%rip), %xmm6
    movsd   %xmm6, -712(%rbp)
    // k=3
    movsd   -736(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gplus3(%rip), %xmm6
    movsd   %xmm6, -704(%rbp)

    // sum alpha+
    movsd   -720(%rbp), %xmm5
    addsd   -712(%rbp), %xmm5
    addsd   -704(%rbp), %xmm5
    // omega+_k
    movsd   -720(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -696(%rbp)
    movsd   -712(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -688(%rbp)
    movsd   -704(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -680(%rbp)

    // qplus_A = f_A * sum(omega+_k P_k) + (1-f_A) q0
    movsd   -800(%rbp), %xmm5
    mulsd   -696(%rbp), %xmm5
    movsd   -792(%rbp), %xmm6
    mulsd   -688(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -784(%rbp), %xmm6
    mulsd   -680(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   const_1(%rip), %xmm6
    subsd   %xmm13, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -672(%rbp)   // qplus_A_v

    // alpha-_k
    movsd   -752(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gminus1(%rip), %xmm6
    movsd   %xmm6, -664(%rbp)
    movsd   -744(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gminus2(%rip), %xmm6
    movsd   %xmm6, -656(%rbp)
    movsd   -736(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gminus3(%rip), %xmm6
    movsd   %xmm6, -648(%rbp)

    // sum alpha-
    movsd   -664(%rbp), %xmm5
    addsd   -656(%rbp), %xmm5
    addsd   -648(%rbp), %xmm5
    // omega-_k
    movsd   -664(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -640(%rbp)
    movsd   -656(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -632(%rbp)
    movsd   -648(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -624(%rbp)

    // qminus_A = f_A * sum(omega-_k M_k) + (1-f_A) q0
    movsd   -776(%rbp), %xmm5
    mulsd   -640(%rbp), %xmm5
    movsd   -768(%rbp), %xmm6
    mulsd   -632(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -760(%rbp), %xmm6
    mulsd   -624(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm13, %xmm5
    movsd   const_1(%rip), %xmm6
    subsd   %xmm13, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -616(%rbp)   // qminus_A_v

    // Positivity check: if (qplus - q0)*(q0 - qminus) <= 0 then both = q0
    movsd   -672(%rbp), %xmm5
    subsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm6
    subsd   -616(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    ucomisd const_0(%rip), %xmm5
    ja      .store_A_recon
    movsd   %xmm2, -672(%rbp)
    movsd   %xmm2, -616(%rbp)
.store_A_recon:
    // Store qplus_A[v] and qminus_A[v] at -448 and -384
    leaq    -448(%rbp), %r9
    addq    %rdx, %r9
    movsd   -672(%rbp), (%r9)
    leaq    -384(%rbp), %r9
    addq    %rdx, %r9
    movsd   -616(%rbp), (%r9)

    // --- Cell B reconstruction (same variable) ---
    // Load stencil for B from base pointers at -680..-648
    movq    -680(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm0
    movq    -672(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm1
    movq    -664(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm2
    movq    -656(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm3
    movq    -648(%rbp), %r9
    addq    %rdx, %r9
    movsd   (%r9), %xmm4

    // Repeat reconstruction for B (using f_B in %xmm14)
    // P1
    movsd   const_1_3(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   const_7_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    subsd   %xmm6, %xmm5
    movsd   const_11_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -800(%rbp)
    // P2
    movsd   const_1_6(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_3(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -792(%rbp)
    // P3
    movsd   const_1_3(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_6(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, -784(%rbp)
    // M1
    movsd   const_1_6(%rip), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -776(%rbp)
    // M2
    movsd   const_1_3(%rip), %xmm5
    mulsd   %xmm1, %xmm5
    movsd   const_5_6(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   const_1_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm5, -768(%rbp)
    // M3
    movsd   const_11_6(%rip), %xmm5
    mulsd   %xmm2, %xmm5
    movsd   const_7_6(%rip), %xmm6
    mulsd   %xmm3, %xmm6
    subsd   %xmm6, %xmm5
    movsd   const_1_3(%rip), %xmm6
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -760(%rbp)

    // beta1
    movsd   %xmm0, %xmm5
    movsd   %xmm1, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   const_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm0, %xmm7
    movsd   %xmm1, %xmm6
    mulsd   const_4(%rip), %xmm6
    subsd   %xmm6, %xmm7
    movsd   const_3(%rip), %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   const_1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -752(%rbp)
    // beta2
    movsd   %xmm1, %xmm5
    movsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   const_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   const_1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -744(%rbp)
    // beta3
    movsd   %xmm2, %xmm5
    movsd   %xmm3, %xmm6
    addsd   %xmm6, %xmm6
    subsd   %xmm6, %xmm5
    addsd   %xmm4, %xmm5
    mulsd   %xmm5, %xmm5
    movsd   const_13_12(%rip), %xmm6
    mulsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm7
    mulsd   const_3(%rip), %xmm7
    movsd   %xmm3, %xmm6
    mulsd   const_4(%rip), %xmm6
    subsd   %xmm6, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    movsd   const_1_4(%rip), %xmm6
    mulsd   %xmm6, %xmm7
    addsd   %xmm7, %xmm5
    movsd   %xmm5, -736(%rbp)

    // tau5
    movsd   -752(%rbp), %xmm5
    subsd   -736(%rbp), %xmm5
    andpd   %xmm15, %xmm5
    movsd   %xmm5, -728(%rbp)

    // alpha+_B
    movsd   -752(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gplus1(%rip), %xmm6
    movsd   %xmm6, -720(%rbp)
    movsd   -744(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gplus2(%rip), %xmm6
    movsd   %xmm6, -712(%rbp)
    movsd   -736(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gplus3(%rip), %xmm6
    movsd   %xmm6, -704(%rbp)

    // sum alpha+
    movsd   -720(%rbp), %xmm5
    addsd   -712(%rbp), %xmm5
    addsd   -704(%rbp), %xmm5
    movsd   -720(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -696(%rbp)
    movsd   -712(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -688(%rbp)
    movsd   -704(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -680(%rbp)

    // qplus_B
    movsd   -800(%rbp), %xmm5
    mulsd   -696(%rbp), %xmm5
    movsd   -792(%rbp), %xmm6
    mulsd   -688(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -784(%rbp), %xmm6
    mulsd   -680(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm14, %xmm5
    movsd   const_1(%rip), %xmm6
    subsd   %xmm14, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -672(%rbp)

    // alpha-_B
    movsd   -752(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gminus1(%rip), %xmm6
    movsd   %xmm6, -664(%rbp)
    movsd   -744(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gminus2(%rip), %xmm6
    movsd   %xmm6, -656(%rbp)
    movsd   -736(%rbp), %xmm5
    addsd   const_1e_36(%rip), %xmm5
    movsd   -728(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    addsd   const_1(%rip), %xmm6
    mulsd   const_gminus3(%rip), %xmm6
    movsd   %xmm6, -648(%rbp)

    // sum alpha-
    movsd   -664(%rbp), %xmm5
    addsd   -656(%rbp), %xmm5
    addsd   -648(%rbp), %xmm5
    movsd   -664(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -640(%rbp)
    movsd   -656(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -632(%rbp)
    movsd   -648(%rbp), %xmm6
    divsd   %xmm5, %xmm6
    movsd   %xmm6, -624(%rbp)

    // qminus_B
    movsd   -776(%rbp), %xmm5
    mulsd   -640(%rbp), %xmm5
    movsd   -768(%rbp), %xmm6
    mulsd   -632(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    movsd   -760(%rbp), %xmm6
    mulsd   -624(%rbp), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   %xmm14, %xmm5
    movsd   const_1(%rip), %xmm6
    subsd   %xmm14, %xmm6
    mulsd   %xmm2, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, -616(%rbp)

    // Positivity check for B
    movsd   -672(%rbp), %xmm5
    subsd   %xmm2, %xmm5
    movsd   %xmm2, %xmm6
    subsd   -616(%rbp), %xmm6
    mulsd   %xmm6, %xmm5
    ucomisd const_0(%rip), %xmm5
    ja      .store_B_recon
    movsd   %xmm2, -672(%rbp)
    movsd   %xmm2, -616(%rbp)
.store_B_recon:
    // Store qplus_B[v] and qminus_B[v] at -320 and -256
    leaq    -320(%rbp), %r9
    addq    %rdx, %r9
    movsd   -672(%rbp), (%r9)
    leaq    -256(%rbp), %r9
    addq    %rdx, %r9
    movsd   -616(%rbp), (%r9)

    incq    %r8
    jmp     .recon_var_loop

.recon_var_loop_end:

    // Now we have reconstructed states:
    // q+_A at -448 (7 doubles), q-_A at -384
    // q+_B at -320, q-_B at -256

    // Face states: V_L = q+_A, V_R = q-_B
    // Load components
    movsd   -448(%rbp), %xmm0   // rho_L
    movsd   -440(%rbp), %xmm1   // u_L
    movsd   -432(%rbp), %xmm2   // v_L
    movsd   -424(%rbp), %xmm3   // w_L
    movsd   -416(%rbp), %xmm4   // p_L
    movsd   -408(%rbp), %xmm5   // gamma_L
    movsd   -400(%rbp), %xmm6   // eps_L
    // V_R:
    movsd   -256(%rbp), %xmm7   // rho_R
    movsd   -248(%rbp), %xmm8   // u_R
    movsd   -240(%rbp), %xmm9   // v_R
    movsd   -232(%rbp), %xmm10  // w_R
    movsd   -224(%rbp), %xmm11  // p_R
    movsd   -216(%rbp), %xmm12  // gamma_R
    movsd   -208(%rbp), %xmm13  // eps_R

    // Apply floors: rho_s = max(smalldens, rho_s), p_s = max(smallpres, p_s)
    movsd   -24(%rbp), %xmm14   // smalldens
    movsd   -32(%rbp), %xmm15   // smallpres
    maxsd   %xmm14, %xmm0
    maxsd   %xmm14, %xmm7
    maxsd   %xmm15, %xmm4
    maxsd   %xmm15, %xmm11

    // Check tiny condition: if (0 < rho < tiny) or (0 < p < tiny) for either side -> F^R = 0
    movsd   -16(%rbp), %xmm14   // tiny
    xorl    %eax, %eax          // flag for zero flux
    // rho_L
    ucomisd %xmm0, %xmm14
    jbe     .check_p_L
    ucomisd %xmm14, %xmm0
    jbe     .check_p_L
    movl    $1, %eax
.check_p_L:
    ucomisd %xmm4, %xmm14
    jbe     .check_rho_R
    ucomisd %xmm14, %xmm4
    jbe     .check_rho_R
    movl    $1, %eax
.check_rho_R:
    ucomisd %xmm7, %xmm14
    jbe     .check_p_R
    ucomisd %xmm14, %xmm7
    jbe     .check_p_R
    movl    $1, %eax
.check_p_R:
    ucomisd %xmm11, %xmm14
    jbe     .riemann_continue
    ucomisd %xmm14, %xmm11
    jbe     .riemann_continue
    movl    $1, %eax
.riemann_continue:
    testl   %eax, %eax
    jne     .zero_flux

    // Riemann solver
    // Compute sound speeds
    // c_L = sqrt(gamma_L * p_L / rho_L)
    movsd   %xmm5, %xmm14
    mulsd   %xmm4, %xmm14
    divsd   %xmm0, %xmm14
    sqrtsd  %xmm14, %xmm14
    movsd   %xmm14, -800(%rbp)  // c_L
    // c_R
    movsd   %xmm12, %xmm14
    mulsd   %xmm11, %xmm14
    divsd   %xmm7, %xmm14
    sqrtsd  %xmm14, %xmm14
    movsd   %xmm14, -792(%rbp)  // c_R

    // S_L = min(u_L - c_L, u_R - c_R)
    movsd   %xmm1, %xmm14
    subsd   -800(%rbp), %xmm14
    movsd   %xmm8, %xmm15
    subsd   -792(%rbp), %xmm15
    minsd   %xmm15, %xmm14
    movsd   %xmm14, -784(%rbp)  // S_L
    // S_R = max(u_L + c_L, u_R + c_R)
    movsd   %xmm1, %xmm14
    addsd   -800(%rbp), %xmm14
    movsd   %xmm8, %xmm15
    addsd   -792(%rbp), %xmm15
    maxsd   %xmm15, %xmm14
    movsd   %xmm14, -776(%rbp)  // S_R

    // E_L = 0.5 * rho_L * (u_L^2+v_L^2+w_L^2) + eps_L
    movsd   %xmm1, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm3, %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm0, %xmm14
    movsd   const_0p5(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm6, %xmm14
    movsd   %xmm14, -768(%rbp)  // E_L
    // E_R
    movsd   %xmm8, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm9, %xmm15
    mulsd   %xmm9, %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm10, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm7, %xmm14
    mulsd   const_0p5(%rip), %xmm14
    addsd   %xmm13, %xmm14
    movsd   %xmm14, -760(%rbp)  // E_R

    // q* = (rho_R u_R (S_R - u_R) - rho_L u_L (S_L - u_L) + p_L - p_R) / (rho_R (S_R - u_R) - rho_L (S_L - u_L))
    // Compute S_R - u_R and S_L - u_L
    movsd   -776(%rbp), %xmm14  // S_R
    subsd   %xmm8, %xmm14       // S_R - u_R
    movsd   %xmm14, -752(%rbp)
    movsd   -784(%rbp), %xmm14  // S_L
    subsd   %xmm1, %xmm14       // S_L - u_L
    movsd   %xmm14, -744(%rbp)

    // Denominator = rho_R*(S_R-u_R) - rho_L*(S_L-u_L)
    movsd   %xmm7, %xmm14
    mulsd   -752(%rbp), %xmm14
    movsd   %xmm0, %xmm15
    mulsd   -744(%rbp), %xmm15
    subsd   %xmm15, %xmm14
    movsd   %xmm14, -736(%rbp)  // denom

    // Numerator = rho_R u_R (S_R-u_R) - rho_L u_L (S_L-u_L) + p_L - p_R
    movsd   %xmm8, %xmm14
    mulsd   %xmm7, %xmm14       // rho_R u_R
    mulsd   -752(%rbp), %xmm14  // * (S_R-u_R)
    movsd   %xmm1, %xmm15
    mulsd   %xmm0, %xmm15       // rho_L u_L
    mulsd   -744(%rbp), %xmm15  // * (S_L-u_L)
    subsd   %xmm15, %xmm14
    addsd   %xmm4, %xmm14       // + p_L
    subsd   %xmm11, %xmm14      // - p_R
    // q* = numerator / denom
    divsd   -736(%rbp), %xmm14
    movsd   %xmm14, -728(%rbp)  // q_star

    // p* = rho_L (S_L - u_L) (q* - u_L) + p_L
    movsd   %xmm0, %xmm14
    mulsd   -744(%rbp), %xmm14  // rho_L (S_L-u_L)
    movsd   -728(%rbp), %xmm15
    subsd   %xmm1, %xmm15       // q* - u_L
    mulsd   %xmm15, %xmm14
    addsd   %xmm4, %xmm14
    movsd   %xmm14, -720(%rbp)  // p_star

    // Compute fluxes F_L and F_R (5 components each)
    // F_L = (rho_L u_L, rho_L u_L^2 + p_L, rho_L u_L v_L, rho_L u_L w_L, (E_L + p_L) u_L)
    // Store at -880..-848 (5 doubles)
    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm14, -880(%rbp)  // mass flux
    movsd   %xmm1, %xmm15
    mulsd   %xmm1, %xmm15
    mulsd   %xmm0, %xmm15
    addsd   %xmm4, %xmm15
    movsd   %xmm15, -872(%rbp)  // x-momentum
    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   %xmm14, -864(%rbp)  // y-momentum
    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    mulsd   %xmm3, %xmm14
    movsd   %xmm14, -856(%rbp)  // z-momentum
    movsd   -768(%rbp), %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm14, -848(%rbp)  // energy flux

    // F_R
    movsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm14, -840(%rbp)
    movsd   %xmm8, %xmm15
    mulsd   %xmm8, %xmm15
    mulsd   %xmm7, %xmm15
    addsd   %xmm11, %xmm15
    movsd   %xmm15, -832(%rbp)
    movsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm9, %xmm14
    movsd   %xmm14, -824(%rbp)
    movsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   %xmm14, -816(%rbp)
    movsd   -760(%rbp), %xmm14
    addsd   %xmm11, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm14, -808(%rbp)

    // Compute U*_L and U*_R for HLLC flux
    // N_L = S_L - u_L (already at -744), N_R = S_R - u_R (at -752)
    // D_L = S_L - q* = -784 - q*? Wait S_L is at -784, q* at -728
    movsd   -784(%rbp), %xmm14
    subsd   -728(%rbp), %xmm14
    movsd   %xmm14, -712(%rbp)  // D_L
    movsd   -776(%rbp), %xmm14
    subsd   -728(%rbp), %xmm14
    movsd   %xmm14, -704(%rbp)  // D_R

    // U*_L = (rho_L N_L/D_L, (rho_L N_L/D_L) q*, rho_L v_L N_L/D_L, rho_L w_L N_L/D_L, (E_L N_L + p* q* - p_L u_L)/D_L)
    // Compute rho_L N_L / D_L
    movsd   %xmm0, %xmm14
    mulsd   -744(%rbp), %xmm14
    divsd   -712(%rbp), %xmm14
    movsd   %xmm14, -696(%rbp)  // rho*_L
    // Component 2: rho*_L q*
    movsd   %xmm14, %xmm15
    mulsd   -728(%rbp), %xmm15
    movsd   %xmm15, -688(%rbp)
    // Component 3: rho_L v_L N_L / D_L
    movsd   %xmm0, %xmm14
    mulsd   %xmm2, %xmm14
    mulsd   -744(%rbp), %xmm14
    divsd   -712(%rbp), %xmm14
    movsd   %xmm14, -680(%rbp)
    // Component 4: rho_L w_L N_L / D_L
    movsd   %xmm0, %xmm14
    mulsd   %xmm3, %xmm14
    mulsd   -744(%rbp), %xmm14
    divsd   -712(%rbp), %xmm14
    movsd   %xmm14, -672(%rbp)
    // Component 5: (E_L N_L + p* q* - p_L u_L) / D_L
    movsd   -768(%rbp), %xmm14
    mulsd   -744(%rbp), %xmm14
    movsd   -720(%rbp), %xmm15
    mulsd   -728(%rbp), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm4, %xmm15
    mulsd   %xmm1, %xmm15
    subsd   %xmm15, %xmm14
    divsd   -712(%rbp), %xmm14
    movsd   %xmm14, -664(%rbp)

    // U*_R similarly
    // N_R = S_R - u_R (at -752)
    // D_R = S_R - q* (at -704)
    movsd   %xmm7, %xmm14
    mulsd   -752(%rbp), %xmm14
    divsd   -704(%rbp), %xmm14
    movsd   %xmm14, -656(%rbp)  // rho*_R
    // rho*_R q*
    movsd   %xmm14, %xmm15
    mulsd   -728(%rbp), %xmm15
    movsd   %xmm15, -648(%rbp)
    // rho*_R v_R
    movsd   %xmm7, %xmm14
    mulsd   %xmm9, %xmm14
    mulsd   -752(%rbp), %xmm14
    divsd   -704(%rbp), %xmm14
    movsd   %xmm14, -640(%rbp)
    // rho*_R w_R
    movsd   %xmm7, %xmm14
    mulsd   %xmm10, %xmm14
    mulsd   -752(%rbp), %xmm14
    divsd   -704(%rbp), %xmm14
    movsd   %xmm14, -632(%rbp)
    // E*_R
    movsd   -760(%rbp), %xmm14
    mulsd   -752(%rbp), %xmm14
    movsd   -720(%rbp), %xmm15
    mulsd   -728(%rbp), %xmm15
    addsd   %xmm15, %xmm14
    movsd   %xmm11, %xmm15
    mulsd   %xmm8, %xmm15
    subsd   %xmm15, %xmm14
    divsd   -704(%rbp), %xmm14
    movsd   %xmm14, -624(%rbp)

    // Compute U_L and U_R from face states
    // U_L = (rho_L, rho_L u_L, rho_L v_L, rho_L w_L, E_L)
    movsd   %xmm0, -920(%rbp)   // rho_L
    movsd   %xmm0, %xmm14
    mulsd   %xmm1, %xmm14
    movsd   %xmm14, -912(%rbp)  // rho_L u_L
    movsd   %xmm0, %xmm14
    mulsd   %xmm2, %xmm14
    movsd   %xmm14, -904(%rbp)  // rho_L v_L
    movsd   %xmm0, %xmm14
    mulsd   %xmm3, %xmm14
    movsd   %xmm14, -896(%rbp)  // rho_L w_L
    movsd   -768(%rbp), %xmm14
    movsd   %xmm14, -888(%rbp)  // E_L

    // U_R
    movsd   %xmm7, -880(%rbp)   // rho_R
    movsd   %xmm7, %xmm14
    mulsd   %xmm8, %xmm14
    movsd   %xmm14, -872(%rbp)  // rho_R u_R
    movsd   %xmm7, %xmm14
    mulsd   %xmm9, %xmm14
    movsd   %xmm14, -864(%rbp)  // rho_R v_R
    movsd   %xmm7, %xmm14
    mulsd   %xmm10, %xmm14
    movsd   %xmm14, -856(%rbp)  // rho_R w_R
    movsd   -760(%rbp), %xmm14
    movsd   %xmm14, -848(%rbp)  // E_R

    // Now flux selection
    // F^R = F_L if S_L >= 0
    //       F_L + S_L (U*_L - U_L) if S_L < 0 and q* >= 0
    //       F_R + S_R (U*_R - U_R) if S_L < 0, q* < 0 and S_R >= 0
    //       F_R otherwise

    ucomisd const_0(%rip), -784(%rbp)  // S_L >= 0?
    jae     .case_FL
    // S_L < 0
    ucomisd const_0(%rip), -728(%rbp)  // q* >= 0?
    jae     .case_FL_SL
    // q* < 0
    ucomisd const_0(%rip), -776(%rbp)  // S_R >= 0?
    jae     .case_FR_SR
    // S_R < 0
    // F^R = F_R
    movsd   -840(%rbp), %xmm0
    movsd   -832(%rbp), %xmm1
    movsd   -824(%rbp), %xmm2
    movsd   -816(%rbp), %xmm3
    movsd   -808(%rbp), %xmm4
    jmp     .flux_done

.case_FL:
    movsd   -880(%rbp), %xmm0
    movsd   -872(%rbp), %xmm1
    movsd   -864(%rbp), %xmm2
    movsd   -856(%rbp), %xmm3
    movsd   -848(%rbp), %xmm4
    jmp     .flux_done

.case_FL_SL:
    // F^R = F_L + S_L (U*_L - U_L)
    movsd   -784(%rbp), %xmm10  // S_L
    // Component 0
    movsd   -696(%rbp), %xmm11
    subsd   -920(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -880(%rbp), %xmm11
    movsd   %xmm11, %xmm0
    // Component 1
    movsd   -688(%rbp), %xmm11
    subsd   -912(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -872(%rbp), %xmm11
    movsd   %xmm11, %xmm1
    // Component 2
    movsd   -680(%rbp), %xmm11
    subsd   -904(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -864(%rbp), %xmm11
    movsd   %xmm11, %xmm2
    // Component 3
    movsd   -672(%rbp), %xmm11
    subsd   -896(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -856(%rbp), %xmm11
    movsd   %xmm11, %xmm3
    // Component 4
    movsd   -664(%rbp), %xmm11
    subsd   -888(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -848(%rbp), %xmm11
    movsd   %xmm11, %xmm4
    jmp     .flux_done

.case_FR_SR:
    // F^R = F_R + S_R (U*_R - U_R)
    movsd   -776(%rbp), %xmm10  // S_R
    movsd   -656(%rbp), %xmm11
    subsd   -880(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -840(%rbp), %xmm11
    movsd   %xmm11, %xmm0
    movsd   -648(%rbp), %xmm11
    subsd   -872(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -832(%rbp), %xmm11
    movsd   %xmm11, %xmm1
    movsd   -640(%rbp), %xmm11
    subsd   -864(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -824(%rbp), %xmm11
    movsd   %xmm11, %xmm2
    movsd   -632(%rbp), %xmm11
    subsd   -856(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -816(%rbp), %xmm11
    movsd   %xmm11, %xmm3
    movsd   -624(%rbp), %xmm11
    subsd   -848(%rbp), %xmm11
    mulsd   %xmm10, %xmm11
    addsd   -808(%rbp), %xmm11
    movsd   %xmm11, %xmm4

.flux_done:
    // Hybrid Riemann solver if hybrid != 0 and H
    movq    -48(%rbp), %rax
    testq   %rax, %rax
    je      .no_hybrid
    // Check H = (shock_A != 0) or (shock_B != 0)
    movq    %r15, %rax
    movl    4(%rax,%rdi,8), %eax   // shock[f] for cell A = f-1? shock[i+1] for cell i
    // shock_A = shock[f] (since A = f-1, shock_A = shock[(f-1)+1] = shock[f])
    // shock_B = shock[f+1]
    testl   %eax, %eax
    jne     .do_hybrid
    movl    12(%rax,%rdi,8), %eax  // shock[f+1]
    testl   %eax, %eax
    je      .no_hybrid
.do_hybrid:
    // Hybrid flux:
    // F^R = F_L if S_L > 0
    //       F_R if S_L <= 0 and S_R < 0
    //       (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L) otherwise
    ucomisd const_0(%rip), -784(%rbp)  // S_L > 0?
    ja      .hybrid_FL
    ucomisd const_0(%rip), -776(%rbp)  // S_R < 0?
    jb      .hybrid_FR
    // Otherwise: (S_R F_L - S_L F_R + S_R S_L (U_R - U_L)) / (S_R - S_L)
    // We have F_L at -880..-848, F_R at -840..-808
    // U_L at -920..-888, U_R at -880..-848 (overlap! need to fix)
    // Actually U_R stored at -880..-848, but F_L also at -880..-848. Conflict.
    // We'll recompute U_L and U_R from face states (already in registers earlier)
    // But we can reload from stack where we saved them.
    // U_L at -920..-888, U_R at -880..-848 (but F_L overwrote -880..-848)
    // Let's recompute U_R - U_L components:
    // U_R0 - U_L0 = rho_R - rho_L
    movsd   -256(%rbp), %xmm5
    subsd   -448(%rbp), %xmm5
    // U_R1 - U_L1 = rho_R u_R - rho_L u_L
    movsd   -256(%rbp), %xmm6
    mulsd   -248(%rbp), %xmm6
    movsd   -448(%rbp), %xmm7
    mulsd   -440(%rbp), %xmm7
    subsd   %xmm7, %xmm6
    // U_R2 - U_L2 = rho_R v_R - rho_L v_L
    movsd   -256(%rbp), %xmm7
    mulsd   -240(%rbp), %xmm7
    movsd   -448(%rbp), %xmm8
    mulsd   -432(%rbp), %xmm8
    subsd   %xmm8, %xmm7
    // U_R3 - U_L3 = rho_R w_R - rho_L w_L
    movsd   -256(%rbp), %xmm8
    mulsd   -232(%rbp), %xmm8
    movsd   -448(%rbp), %xmm9
    mulsd   -424(%rbp), %xmm9
    subsd   %xmm9, %xmm8
    // U_R4 - U_L4 = E_R - E_L
    movsd   -760(%rbp), %xmm9
    subsd   -768(%rbp), %xmm9

    // Compute S_R * S_L
    movsd   -776(%rbp), %xmm10
    mulsd   -784(%rbp), %xmm10

    // Compute S_R - S_L
    movsd   -776(%rbp), %xmm11
    subsd   -784(%rbp), %xmm11

    // For each component: (S_R * F_L - S_L * F_R + S_R*S_L*(U_R-U_L)) / (S_R - S_L)
    // Component 0
    movsd   -776(%rbp), %xmm12
    mulsd   -880(%rbp), %xmm12  // S_R * F_L
    movsd   -784(%rbp), %xmm13
    mulsd   -840(%rbp), %xmm13  // S_L * F_R
    subsd   %xmm13, %xmm12
    movsd   %xmm10, %xmm13
    mulsd   %xmm5, %xmm13       // S_R*S_L*(U_R-U_L)
    addsd   %xmm13, %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, %xmm0
    // Component 1
    movsd   -776(%rbp), %xmm12
    mulsd   -872(%rbp), %xmm12
    movsd   -784(%rbp), %xmm13
    mulsd   -832(%rbp), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm10, %xmm13
    mulsd   %xmm6, %xmm13
    addsd   %xmm13, %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, %xmm1
    // Component 2
    movsd   -776(%rbp), %xmm12
    mulsd   -864(%rbp), %xmm12
    movsd   -784(%rbp), %xmm13
    mulsd   -824(%rbp), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm10, %xmm13
    mulsd   %xmm7, %xmm13
    addsd   %xmm13, %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, %xmm2
    // Component 3
    movsd   -776(%rbp), %xmm12
    mulsd   -856(%rbp), %xmm12
    movsd   -784(%rbp), %xmm13
    mulsd   -816(%rbp), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm10, %xmm13
    mulsd   %xmm8, %xmm13
    addsd   %xmm13, %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, %xmm3
    // Component 4
    movsd   -776(%rbp), %xmm12
    mulsd   -848(%rbp), %xmm12
    movsd   -784(%rbp), %xmm13
    mulsd   -808(%rbp), %xmm13
    subsd   %xmm13, %xmm12
    movsd   %xmm10, %xmm13
    mulsd   %xmm9, %xmm13
    addsd   %xmm13, %xmm12
    divsd   %xmm11, %xmm12
    movsd   %xmm12, %xmm4
    jmp     .no_hybrid

.hybrid_FL:
    movsd   -880(%rbp), %xmm0
    movsd   -872(%rbp), %xmm1
    movsd   -864(%rbp), %xmm2
    movsd   -856(%rbp), %xmm3
    movsd   -848(%rbp), %xmm4
    jmp     .no_hybrid

.hybrid_FR:
    movsd   -840(%rbp), %xmm0
    movsd   -832(%rbp), %xmm1
    movsd   -824(%rbp), %xmm2
    movsd   -816(%rbp), %xmm3
    movsd   -808(%rbp), %xmm4

.no_hybrid:
    // Artificial viscosity
    // nu = cvisc * max(u_A - u_B, 0)
    // u_A from unreconstructed cell A (at -544), u_B at -480
    movsd   -544(%rbp), %xmm5   // u_A
    movsd   -480(%rbp), %xmm6   // u_B
    subsd   %xmm6, %xmm5
    maxsd   const_0(%rip), %xmm5
    mulsd   -40(%rbp), %xmm5    // cvisc
    // nu in xmm5

    // Compute W_A - W_B for 5 components
    // W = (rho, rho*u, rho*v, rho*w, E^v)
    // E^v = 0.5*rho*(u^2+v^2+w^2) + eps
    // Unreconstructed A at -560..-520, B at -496..-456

    // Component 0: rho_A - rho_B
    movsd   -560(%rbp), %xmm6
    subsd   -496(%rbp), %xmm6
    // Component 1: rho_A u_A - rho_B u_B
    movsd   -560(%rbp), %xmm7
    mulsd   -544(%rbp), %xmm7
    movsd   -496(%rbp), %xmm8
    mulsd   -480(%rbp), %xmm8
    subsd   %xmm8, %xmm7
    // Component 2: rho_A v_A - rho_B v_B
    movsd   -560(%rbp), %xmm8
    mulsd   -536(%rbp), %xmm8
    movsd   -496(%rbp), %xmm9
    mulsd   -472(%rbp), %xmm9
    subsd   %xmm9, %xmm8
    // Component 3: rho_A w_A - rho_B w_B
    movsd   -560(%rbp), %xmm9
    mulsd   -528(%rbp), %xmm9
    movsd   -496(%rbp), %xmm10
    mulsd   -464(%rbp), %xmm10
    subsd   %xmm10, %xmm9
    // Component 4: E^v_A - E^v_B
    // E^v_A
    movsd   -544(%rbp), %xmm10
    mulsd   -544(%rbp), %xmm10
    movsd   -536(%rbp), %xmm11
    mulsd   -536(%rbp), %xmm11
    addsd   %xmm11, %xmm10
    movsd   -528(%rbp), %xmm11
    mulsd   -528(%rbp), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   -560(%rbp), %xmm10
    mulsd   const_0p5(%rip), %xmm10
    addsd   -520(%rbp), %xmm10
    // E^v_B
    movsd   -480(%rbp), %xmm11
    mulsd   -480(%rbp), %xmm11
    movsd   -472(%rbp), %xmm12
    mulsd   -472(%rbp), %xmm12
    addsd   %xmm12, %xmm11
    movsd   -464(%rbp), %xmm12
    mulsd   -464(%rbp), %xmm12
    addsd   %xmm12, %xmm11
    mulsd   -496(%rbp), %xmm11
    mulsd   const_0p5(%rip), %xmm11
    addsd   -456(%rbp), %xmm11
    subsd   %xmm11, %xmm10

    // F^v = F^R + nu * (W_A - W_B)
    // F^R in xmm0..xmm4, nu in xmm5
    mulsd   %xmm5, %xmm6
    addsd   %xmm6, %xmm0
    mulsd   %xmm5, %xmm7
    addsd   %xmm7, %xmm1
    mulsd   %xmm5, %xmm8
    addsd   %xmm8, %xmm2
    mulsd   %xmm5, %xmm9
    addsd   %xmm9, %xmm3
    mulsd   %xmm5, %xmm10
    addsd   %xmm10, %xmm4

    jmp     .store_flux

.zero_flux:
    xorpd   %xmm0, %xmm0
    movapd  %xmm0, %xmm1
    movapd  %xmm0, %xmm2
    movapd  %xmm0, %xmm3
    movsd   %xmm0, %xmm4

.store_flux:
    // Store flux for face f: flux[5*f + v]
    // flux base in %rbx, f in %rdi
    // offset = f * 40
    movq    %rdi, %rax
    imulq   $40, %rax
    addq    %rbx, %rax
    movsd   %xmm0, (%rax)
    movsd   %xmm1, 8(%rax)
    movsd   %xmm2, 16(%rax)
    movsd   %xmm3, 24(%rax)
    movsd   %xmm4, 32(%rax)

    // Next face
    incq    %rdi
    jmp     .face_loop

.face_loop_end:
    // Epilogue
    addq    $3072, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size ni_faceflux, .-ni_faceflux
