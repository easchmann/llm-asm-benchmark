.section .rodata
.align 32
// Constants for WENO-Z reconstruction
eps:        .double 1e-36
c1_3:       .double 0.33333333333333333333
c7_6:       .double 1.16666666666666666667
c11_6:      .double 1.83333333333333333333
c1_6:       .double 0.16666666666666666667
c5_6:       .double 0.83333333333333333333
c13_12:     .double 1.08333333333333333333
c1_4:       .double 0.25
gamma_plus_1:  .double 0.1
gamma_plus_2:  .double 0.6
gamma_plus_3:  .double 0.3
gamma_minus_1: .double 0.3
gamma_minus_2: .double 0.6
gamma_minus_3: .double 0.1
one:        .double 1.0
zero:       .double 0.0
// Masks for absolute value and sign manipulation
abs_mask128: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
sign_mask128: .quad 0x8000000000000000, 0x8000000000000000
abs_mask256: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    // Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13

    // Stack frame for saved arguments: smalldens, smallpres, qm_base, qp_base (5*8=40 bytes)
    subq    $40, %rsp

    // Save arguments
    movq    %rdi, %r12            // n -> r12 (callee-saved)
    movq    %r12, %rbx            // loop counter
    movq    %rcx, 16(%rsp)        // qm_base
    movq    %r8, 24(%rsp)         // qp_base
    movsd   %xmm0, (%rsp)         // smalldens
    movsd   %xmm1, 8(%rsp)        // smallpres

    // Set up pointers for main loop
    leaq    112(%rsi), %r8        // q_cell_base = q + 112 (cell 0 base)
    movq    %rcx, %r9             // qm_ptr = qm_base
    movq    %r8, %r10             // qp_ptr = qp_base (r8 held qp arg, now free)
    movq    %rdx, %r11            // flat_ptr = flat

    // Main loop over cells
.Lcell_loop:
    testq   %rbx, %rbx
    jz      .Lcell_loop_end

    // Load flat[i]
    movsd   (%r11), %xmm15

    // Vector part for variables 0-3 (density, x-vel, y-vel, z-vel)
    vmovupd -112(%r8), %ymm0      // q_{i-2}
    vmovupd -56(%r8), %ymm1       // q_{i-1}
    vmovupd (%r8), %ymm2          // q_i
    vmovupd 56(%r8), %ymm3        // q_{i+1}
    vmovupd 112(%r8), %ymm4       // q_{i+2}

    // Compute beta1 = 13/12*(q0-2q1+q2)^2 + 1/4*(q0-4q1+3q2)^2
    vsubpd  %ymm1, %ymm0, %ymm13          // q0 - q1
    vsubpd  %ymm1, %ymm13, %ymm13         // q0 - 2q1
    vaddpd  %ymm2, %ymm13, %ymm13         // tmp1 = q0 - 2q1 + q2

    vsubpd  %ymm1, %ymm0, %ymm14          // q0 - q1
    vsubpd  %ymm1, %ymm14, %ymm14         // q0 - 2q1
    vsubpd  %ymm1, %ymm14, %ymm14         // q0 - 3q1
    vsubpd  %ymm1, %ymm14, %ymm14         // q0 - 4q1
    vaddpd  %ymm2, %ymm14, %ymm14         // + q2
    vaddpd  %ymm2, %ymm14, %ymm14         // + 2q2
    vaddpd  %ymm2, %ymm14, %ymm14         // + 3q2 = tmp2

    vbroadcastsd c13_12(%rip), %ymm15
    vmulpd  %ymm13, %ymm13, %ymm13        // tmp1^2
    vmulpd  %ymm15, %ymm13, %ymm13        // 13/12 * tmp1^2

    vbroadcastsd c1_4(%rip), %ymm15
    vmulpd  %ymm14, %ymm14, %ymm14        // tmp2^2
    vmulpd  %ymm15, %ymm14, %ymm14        // 1/4 * tmp2^2

    vaddpd  %ymm14, %ymm13, %ymm5         // beta1

    // beta2 = 13/12*(q1-2q2+q3)^2 + 1/4*(q1-q3)^2
    vsubpd  %ymm2, %ymm1, %ymm13          // q1 - q2
    vsubpd  %ymm2, %ymm13, %ymm13         // q1 - 2q2
    vaddpd  %ymm3, %ymm13, %ymm13         // tmp1 = q1 - 2q2 + q3

    vsubpd  %ymm3, %ymm1, %ymm14          // tmp2 = q1 - q3

    vbroadcastsd c13_12(%rip), %ymm15
    vmulpd  %ymm13, %ymm13, %ymm13
    vmulpd  %ymm15, %ymm13, %ymm13

    vbroadcastsd c1_4(%rip), %ymm15
    vmulpd  %ymm14, %ymm14, %ymm14
    vmulpd  %ymm15, %ymm14, %ymm14

    vaddpd  %ymm14, %ymm13, %ymm6         // beta2

    // beta3 = 13/12*(q2-2q3+q4)^2 + 1/4*(3q2-4q3+q4)^2
    vsubpd  %ymm3, %ymm2, %ymm13          // q2 - q3
    vsubpd  %ymm3, %ymm13, %ymm13         // q2 - 2q3
    vaddpd  %ymm4, %ymm13, %ymm13         // tmp1 = q2 - 2q3 + q4

    vaddpd  %ymm2, %ymm2, %ymm14          // 2q2
    vaddpd  %ymm2, %ymm14, %ymm14         // 3q2
    vsubpd  %ymm3, %ymm14, %ymm14         // 3q2 - q3
    vsubpd  %ymm3, %ymm14, %ymm14         // 3q2 - 2q3
    vsubpd  %ymm3, %ymm14, %ymm14         // 3q2 - 3q3
    vsubpd  %ymm3, %ymm14, %ymm14         // 3q2 - 4q3
    vaddpd  %ymm4, %ymm14, %ymm14         // tmp2 = 3q2 - 4q3 + q4

    vbroadcastsd c13_12(%rip), %ymm15
    vmulpd  %ymm13, %ymm13, %ymm13
    vmulpd  %ymm15, %ymm13, %ymm13

    vbroadcastsd c1_4(%rip), %ymm15
    vmulpd  %ymm14, %ymm14, %ymm14
    vmulpd  %ymm15, %ymm14, %ymm14

    vaddpd  %ymm14, %ymm13, %ymm7         // beta3

    // tau5 = |beta1 - beta3|
    vsubpd  %ymm7, %ymm5, %ymm8
    vandpd  abs_mask256(%rip), %ymm8, %ymm8

    // Initialize accumulators for plus weights
    vxorpd  %ymm9, %ymm9, %ymm9           // sum_alpha_plus
    vxorpd  %ymm10, %ymm10, %ymm10        // num_plus

    // k=1 plus
    vbroadcastsd eps(%rip), %ymm13
    vaddpd  %ymm5, %ymm13, %ymm13
    vdivpd  %ymm13, %ymm8, %ymm13         // tau5/(beta1+eps)
    vbroadcastsd one(%rip), %ymm14
    vaddpd  %ymm14, %ymm13, %ymm13        // 1 + ...
    vbroadcastsd gamma_plus_1(%rip), %ymm14
    vmulpd  %ymm14, %ymm13, %ymm13        // alpha1
    vaddpd  %ymm13, %ymm9, %ymm9          // sum_alpha_plus

    // P1 = 1/3 q0 - 7/6 q1 + 11/6 q2
    vbroadcastsd c1_3(%rip), %ymm14
    vmulpd  %ymm0, %ymm14, %ymm14
    vbroadcastsd c7_6(%rip), %ymm15
    vmulpd  %ymm1, %ymm15, %ymm15
    vsubpd  %ymm15, %ymm14, %ymm14
    vbroadcastsd c11_6(%rip), %ymm15
    vmulpd  %ymm2, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14        // P1
    vmulpd  %ymm13, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm10, %ymm10        // num_plus

    // k=2 plus
    vbroadcastsd eps(%rip), %ymm13
    vaddpd  %ymm6, %ymm13, %ymm13
    vdivpd  %ymm13, %ymm8, %ymm13
    vbroadcastsd one(%rip), %ymm14
    vaddpd  %ymm14, %ymm13, %ymm13
    vbroadcastsd gamma_plus_2(%rip), %ymm14
    vmulpd  %ymm14, %ymm13, %ymm13        // alpha2
    vaddpd  %ymm13, %ymm9, %ymm9

    // P2 = -1/6 q1 + 5/6 q2 + 1/3 q3
    vbroadcastsd c1_6(%rip), %ymm14
    vmulpd  %ymm1, %ymm14, %ymm14
    vxorpd  sign_mask128(%rip), %ymm14, %ymm14
    vbroadcastsd c5_6(%rip), %ymm15
    vmulpd  %ymm2, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vbroadcastsd c1_3(%rip), %ymm15
    vmulpd  %ymm3, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14        // P2
    vmulpd  %ymm13, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm10, %ymm10

    // k=3 plus
    vbroadcastsd eps(%rip), %ymm13
    vaddpd  %ymm7, %ymm13, %ymm13
    vdivpd  %ymm13, %ymm8, %ymm13
    vbroadcastsd one(%rip), %ymm14
    vaddpd  %ymm14, %ymm13, %ymm13
    vbroadcastsd gamma_plus_3(%rip), %ymm14
    vmulpd  %ymm14, %ymm13, %ymm13        // alpha3
    vaddpd  %ymm13, %ymm9, %ymm9

    // P3 = 1/3 q2 + 5/6 q3 - 1/6 q4
    vbroadcastsd c1_3(%rip), %ymm14
    vmulpd  %ymm2, %ymm14, %ymm14
    vbroadcastsd c5_6(%rip), %ymm15
    vmulpd  %ymm3, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vbroadcastsd c1_6(%rip), %ymm15
    vmulpd  %ymm4, %ymm15, %ymm15
    vsubpd  %ymm15, %ymm14, %ymm14        // P3
    vmulpd  %ymm13, %ymm14, %ymm14
    vaddpd  %ymm14, %ymm10, %ymm10

    // u_plus = f * (num_plus / sum_alpha_plus) + (1-f)*q2
    vbroadcastsd %xmm15, %ymm15           // broadcast f
    vdivpd  %ymm9, %ymm10, %ymm13         // num_plus / sum_alpha_plus
    vmulpd  %ymm15, %ymm13, %ymm13        // f * ...
    vbroadcastsd one(%rip), %ymm14
    vsubpd  %ymm15, %ymm14, %ymm14        // 1-f
    vmulpd  %ymm2, %ymm14, %ymm14         // (1-f)*q2
    vaddpd  %ymm14, %ymm13, %ymm13        // u_plus in ymm13

    // Minus side
    vxorpd  %ymm11, %ymm11, %ymm11        // sum_alpha_minus
    vxorpd  %ymm12, %ymm12, %ymm12        // num_minus

    // k=1 minus (gamma_minus_1 = 0.3)
    vbroadcastsd eps(%rip), %ymm14
    vaddpd  %ymm5, %ymm14, %ymm14
    vdivpd  %ymm14, %ymm8, %ymm14
    vbroadcastsd one(%rip), %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vbroadcastsd gamma_minus_1(%rip), %ymm15
    vmulpd  %ymm15, %ymm14, %ymm14        // alpha1_minus
    vaddpd  %ymm14, %ymm11, %ymm11

    // M1 = -1/6 q0 + 5/6 q1 + 1/3 q2
    vbroadcastsd c1_6(%rip), %ymm13
    vmulpd  %ymm0, %ymm13, %ymm13
    vxorpd  sign_mask128(%rip), %ymm13, %ymm13
    vbroadcastsd c5_6(%rip), %ymm15
    vmulpd  %ymm1, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm13, %ymm13
    vbroadcastsd c1_3(%rip), %ymm15
    vmulpd  %ymm2, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm13, %ymm13        // M1
    vmulpd  %ymm14, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm12, %ymm12

    // k=2 minus (gamma_minus_2 = 0.6)
    vbroadcastsd eps(%rip), %ymm14
    vaddpd  %ymm6, %ymm14, %ymm14
    vdivpd  %ymm14, %ymm8, %ymm14
    vbroadcastsd one(%rip), %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vbroadcastsd gamma_minus_2(%rip), %ymm15
    vmulpd  %ymm15, %ymm14, %ymm14        // alpha2_minus
    vaddpd  %ymm14, %ymm11, %ymm11

    // M2 = 1/3 q1 + 5/6 q2 - 1/6 q3
    vbroadcastsd c1_3(%rip), %ymm13
    vmulpd  %ymm1, %ymm13, %ymm13
    vbroadcastsd c5_6(%rip), %ymm15
    vmulpd  %ymm2, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm13, %ymm13
    vbroadcastsd c1_6(%rip), %ymm15
    vmulpd  %ymm3, %ymm15, %ymm15
    vsubpd  %ymm15, %ymm13, %ymm13        // M2
    vmulpd  %ymm14, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm12, %ymm12

    // k=3 minus (gamma_minus_3 = 0.1)
    vbroadcastsd eps(%rip), %ymm14
    vaddpd  %ymm7, %ymm14, %ymm14
    vdivpd  %ymm14, %ymm8, %ymm14
    vbroadcastsd one(%rip), %ymm15
    vaddpd  %ymm15, %ymm14, %ymm14
    vbroadcastsd gamma_minus_3(%rip), %ymm15
    vmulpd  %ymm15, %ymm14, %ymm14        // alpha3_minus
    vaddpd  %ymm14, %ymm11, %ymm11

    // M3 = 11/6 q2 - 7/6 q3 + 1/3 q4
    vbroadcastsd c11_6(%rip), %ymm13
    vmulpd  %ymm2, %ymm13, %ymm13
    vbroadcastsd c7_6(%rip), %ymm15
    vmulpd  %ymm3, %ymm15, %ymm15
    vsubpd  %ymm15, %ymm13, %ymm13
    vbroadcastsd c1_3(%rip), %ymm15
    vmulpd  %ymm4, %ymm15, %ymm15
    vaddpd  %ymm15, %ymm13, %ymm13        // M3
    vmulpd  %ymm14, %ymm13, %ymm13
    vaddpd  %ymm13, %ymm12, %ymm12

    // u_minus = f * (num_minus / sum_alpha_minus) + (1-f)*q2
    vbroadcastsd %xmm15, %ymm15           // f
    vdivpd  %ymm11, %ymm12, %ymm13        // num_minus / sum_alpha_minus
    vmulpd  %ymm15, %ymm13, %ymm13        // f * ...
    vbroadcastsd one(%rip), %ymm14
    vsubpd  %ymm15, %ymm14, %ymm14        // 1-f
    vmulpd  %ymm2, %ymm14, %ymm14         // (1-f)*q2
    vaddpd  %ymm14, %ymm13, %ymm14        // u_minus in ymm14

    // Limiter: if (u+ - q_i)*(q_i - u-) <= 0 then u+ = u- = q_i
    vsubpd  %ymm2, %ymm13, %ymm13         // u+ - q2
    vsubpd  %ymm14, %ymm2, %ymm14         // q2 - u-
    vmulpd  %ymm14, %ymm13, %ymm13        // product
    vxorpd  %ymm15, %ymm15, %ymm15        // zero
    vcmppd  $2, %ymm13, %ymm15, %ymm15    // mask = (product <= 0)
    vblendvpd %ymm15, %ymm2, %ymm13, %ymm13  // u+ = blend(u+, q2, mask)
    vblendvpd %ymm15, %ymm2, %ymm14, %ymm14  // u- = blend(u-, q2, mask)

    // Store vector results (vars 0-3)
    vmovupd %ymm13, (%r10)                // qp
    vmovupd %ymm14, (%r9)                 // qm

    // Scalar part for variables 4,5,6 (pressure, gamma, internal energy)
    // Variable 4 (pressure) at offset 32
    movsd   -80(%r8), %xmm0               // q_{i-2}
    movsd   -24(%r8), %xmm1               // q_{i-1}
    movsd   32(%r8), %xmm2                // q_i
    movsd   88(%r8), %xmm3                // q_{i+1}
    movsd   144(%r8), %xmm4               // q_{i+2}

    // beta1
    movsd   %xmm0, %xmm13
    subsd   %xmm1, %xmm13
    subsd   %xmm1, %xmm13
    addsd   %xmm2, %xmm13
    movsd   %xmm0, %xmm14
    subsd   %xmm1, %xmm14
    subsd   %xmm1, %xmm14
    subsd   %xmm1, %xmm14
    subsd   %xmm1, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   c13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   c1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, %xmm5

    // beta2
    movsd   %xmm1, %xmm13
    subsd   %xmm2, %xmm13
    subsd   %xmm2, %xmm13
    addsd   %xmm3, %xmm13
    movsd   %xmm1, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   c13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   c1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, %xmm6

    // beta3
    movsd   %xmm2, %xmm13
    subsd   %xmm3, %xmm13
    subsd   %xmm3, %xmm13
    addsd   %xmm4, %xmm13
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    subsd   %xmm3, %xmm14
    subsd   %xmm3, %xmm14
    subsd   %xmm3, %xmm14
    subsd   %xmm3, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   c13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   c1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, %xmm7

    // tau5
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   abs_mask128(%rip), %xmm8

    // sum_alpha_plus, num_plus
    xorpd   %xmm9, %xmm9
    xorpd   %xmm10, %xmm10

    // k=1 plus
    movsd   eps(%rip), %xmm13
    addsd   %xmm5, %xmm13
    divsd   %xmm13, %xmm8
    movsd   one(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   gamma_plus_1(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm9

    // P1
    movsd   c1_3(%rip), %xmm14
    mulsd   %xmm0, %xmm14
    movsd   c7_6(%rip), %xmm15
    mulsd   %xmm1, %xmm15
    subsd   %xmm15, %xmm14
    movsd   c11_6(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm10

    // k=2 plus
    movsd   eps(%rip), %xmm13
    addsd   %xmm6, %xmm13
    divsd   %xmm13, %xmm8
    movsd   one(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   gamma_plus_2(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm9

    // P2
    movsd   c1_6(%rip), %xmm14
    mulsd   %xmm1, %xmm14
    xorpd   sign_mask128(%rip), %xmm14
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   c1_3(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm10

    // k=3 plus
    movsd   eps(%rip), %xmm13
    addsd   %xmm7, %xmm13
    divsd   %xmm13, %xmm8
    movsd   one(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   gamma_plus_3(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm9

    // P3
    movsd   c1_3(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    movsd   c1_6(%rip), %xmm15
    mulsd   %xmm4, %xmm15
    subsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm10

    // u_plus
    divsd   %xmm9, %xmm10
    mulsd   %xmm15, %xmm10               // f in xmm15
    movsd   one(%rip), %xmm13
    subsd   %xmm15, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm10
    movsd   %xmm10, %xmm13               // u_plus

    // minus
    xorpd   %xmm11, %xmm11
    xorpd   %xmm12, %xmm12

    // k=1 minus
    movsd   eps(%rip), %xmm14
    addsd   %xmm5, %xmm14
    divsd   %xmm14, %xmm8
    movsd   one(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   gamma_minus_1(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm11

    // M1
    movsd   c1_6(%rip), %xmm13
    mulsd   %xmm0, %xmm13
    xorpd   sign_mask128(%rip), %xmm13
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm1, %xmm15
    addsd   %xmm15, %xmm13
    movsd   c1_3(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    // k=2 minus
    movsd   eps(%rip), %xmm14
    addsd   %xmm6, %xmm14
    divsd   %xmm14, %xmm8
    movsd   one(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   gamma_minus_2(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm11

    // M2
    movsd   c1_3(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm13
    movsd   c1_6(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    subsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    // k=3 minus
    movsd   eps(%rip), %xmm14
    addsd   %xmm7, %xmm14
    divsd   %xmm14, %xmm8
    movsd   one(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   gamma_minus_3(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm11

    // M3
    movsd   c11_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   c7_6(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    subsd   %xmm15, %xmm13
    movsd   c1_3(%rip), %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    // u_minus
    divsd   %xmm11, %xmm12
    mulsd   %xmm15, %xmm12
    movsd   one(%rip), %xmm13
    subsd   %xmm15, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, %xmm14               // u_minus

    // Limiter
    movsd   %xmm13, %xmm0
    subsd   %xmm2, %xmm0                 // u+ - q2
    movsd   %xmm2, %xmm1
    subsd   %xmm14, %xmm1                // q2 - u-
    mulsd   %xmm1, %xmm0                 // product
    ucomisd zero(%rip), %xmm0            // compare product with 0
    jbe     .Lset_q2_v4
    jmp     .Lstore_v4
.Lset_q2_v4:
    movsd   %xmm2, %xmm13
    movsd   %xmm2, %xmm14
.Lstore_v4:
    movsd   %xmm13, 32(%r10)             // qp + 32
    movsd   %xmm14, 32(%r9)              // qm + 32

    // Variable 5 (gamma) at offset 40
    movsd   -72(%r8), %xmm0
    movsd   -16(%r8), %xmm1
    movsd   40(%r8), %xmm2
    movsd   96(%r8), %xmm3
    movsd   152(%r8), %xmm4

    // beta1
    movsd   %xmm0, %xmm13
    subsd   %xmm1, %xmm13
    subsd   %xmm1, %xmm13
    addsd   %xmm2, %xmm13
    movsd   %xmm0, %xmm14
    subsd   %xmm1, %xmm14
    subsd   %xmm1, %xmm14
    subsd   %xmm1, %xmm14
    subsd   %xmm1, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   c13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   c1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, %xmm5

    // beta2
    movsd   %xmm1, %xmm13
    subsd   %xmm2, %xmm13
    subsd   %xmm2, %xmm13
    addsd   %xmm3, %xmm13
    movsd   %xmm1, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   c13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   c1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, %xmm6

    // beta3
    movsd   %xmm2, %xmm13
    subsd   %xmm3, %xmm13
    subsd   %xmm3, %xmm13
    addsd   %xmm4, %xmm13
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    subsd   %xmm3, %xmm14
    subsd   %xmm3, %xmm14
    subsd   %xmm3, %xmm14
    subsd   %xmm3, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   c13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   c1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, %xmm7

    // tau5
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   abs_mask128(%rip), %xmm8

    // sum_alpha_plus, num_plus
    xorpd   %xmm9, %xmm9
    xorpd   %xmm10, %xmm10

    // k=1 plus
    movsd   eps(%rip), %xmm13
    addsd   %xmm5, %xmm13
    divsd   %xmm13, %xmm8
    movsd   one(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   gamma_plus_1(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm9

    // P1
    movsd   c1_3(%rip), %xmm14
    mulsd   %xmm0, %xmm14
    movsd   c7_6(%rip), %xmm15
    mulsd   %xmm1, %xmm15
    subsd   %xmm15, %xmm14
    movsd   c11_6(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm10

    // k=2 plus
    movsd   eps(%rip), %xmm13
    addsd   %xmm6, %xmm13
    divsd   %xmm13, %xmm8
    movsd   one(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   gamma_plus_2(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm9

    // P2
    movsd   c1_6(%rip), %xmm14
    mulsd   %xmm1, %xmm14
    xorpd   sign_mask128(%rip), %xmm14
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   c1_3(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm10

    // k=3 plus
    movsd   eps(%rip), %xmm13
    addsd   %xmm7, %xmm13
    divsd   %xmm13, %xmm8
    movsd   one(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   gamma_plus_3(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm9

    // P3
    movsd   c1_3(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    movsd   c1_6(%rip), %xmm15
    mulsd   %xmm4, %xmm15
    subsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm10

    // u_plus
    divsd   %xmm9, %xmm10
    mulsd   %xmm15, %xmm10
    movsd   one(%rip), %xmm13
    subsd   %xmm15, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm10
    movsd   %xmm10, %xmm13

    // minus
    xorpd   %xmm11, %xmm11
    xorpd   %xmm12, %xmm12

    // k=1 minus
    movsd   eps(%rip), %xmm14
    addsd   %xmm5, %xmm14
    divsd   %xmm14, %xmm8
    movsd   one(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   gamma_minus_1(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm11

    // M1
    movsd   c1_6(%rip), %xmm13
    mulsd   %xmm0, %xmm13
    xorpd   sign_mask128(%rip), %xmm13
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm1, %xmm15
    addsd   %xmm15, %xmm13
    movsd   c1_3(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    // k=2 minus
    movsd   eps(%rip), %xmm14
    addsd   %xmm6, %xmm14
    divsd   %xmm14, %xmm8
    movsd   one(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   gamma_minus_2(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm11

    // M2
    movsd   c1_3(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm13
    movsd   c1_6(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    subsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    // k=3 minus
    movsd   eps(%rip), %xmm14
    addsd   %xmm7, %xmm14
    divsd   %xmm14, %xmm8
    movsd   one(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   gamma_minus_3(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm11

    // M3
    movsd   c11_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   c7_6(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    subsd   %xmm15, %xmm13
    movsd   c1_3(%rip), %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    // u_minus
    divsd   %xmm11, %xmm12
    mulsd   %xmm15, %xmm12
    movsd   one(%rip), %xmm13
    subsd   %xmm15, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, %xmm14

    // Limiter
    movsd   %xmm13, %xmm0
    subsd   %xmm2, %xmm0
    movsd   %xmm2, %xmm1
    subsd   %xmm14, %xmm1
    mulsd   %xmm1, %xmm0
    ucomisd zero(%rip), %xmm0
    jbe     .Lset_q2_v5
    jmp     .Lstore_v5
.Lset_q2_v5:
    movsd   %xmm2, %xmm13
    movsd   %xmm2, %xmm14
.Lstore_v5:
    movsd   %xmm13, 40(%r10)
    movsd   %xmm14, 40(%r9)

    // Variable 6 (internal energy) at offset 48
    movsd   -64(%r8), %xmm0
    movsd   -8(%r8), %xmm1
    movsd   48(%r8), %xmm2
    movsd   104(%r8), %xmm3
    movsd   160(%r8), %xmm4

    // beta1
    movsd   %xmm0, %xmm13
    subsd   %xmm1, %xmm13
    subsd   %xmm1, %xmm13
    addsd   %xmm2, %xmm13
    movsd   %xmm0, %xmm14
    subsd   %xmm1, %xmm14
    subsd   %xmm1, %xmm14
    subsd   %xmm1, %xmm14
    subsd   %xmm1, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   c13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   c1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, %xmm5

    // beta2
    movsd   %xmm1, %xmm13
    subsd   %xmm2, %xmm13
    subsd   %xmm2, %xmm13
    addsd   %xmm3, %xmm13
    movsd   %xmm1, %xmm14
    subsd   %xmm3, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   c13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   c1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, %xmm6

    // beta3
    movsd   %xmm2, %xmm13
    subsd   %xmm3, %xmm13
    subsd   %xmm3, %xmm13
    addsd   %xmm4, %xmm13
    movsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    addsd   %xmm2, %xmm14
    subsd   %xmm3, %xmm14
    subsd   %xmm3, %xmm14
    subsd   %xmm3, %xmm14
    subsd   %xmm3, %xmm14
    addsd   %xmm4, %xmm14
    mulsd   %xmm13, %xmm13
    mulsd   c13_12(%rip), %xmm13
    mulsd   %xmm14, %xmm14
    mulsd   c1_4(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   %xmm13, %xmm7

    // tau5
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   abs_mask128(%rip), %xmm8

    // sum_alpha_plus, num_plus
    xorpd   %xmm9, %xmm9
    xorpd   %xmm10, %xmm10

    // k=1 plus
    movsd   eps(%rip), %xmm13
    addsd   %xmm5, %xmm13
    divsd   %xmm13, %xmm8
    movsd   one(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   gamma_plus_1(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm9

    // P1
    movsd   c1_3(%rip), %xmm14
    mulsd   %xmm0, %xmm14
    movsd   c7_6(%rip), %xmm15
    mulsd   %xmm1, %xmm15
    subsd   %xmm15, %xmm14
    movsd   c11_6(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm10

    // k=2 plus
    movsd   eps(%rip), %xmm13
    addsd   %xmm6, %xmm13
    divsd   %xmm13, %xmm8
    movsd   one(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   gamma_plus_2(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm9

    // P2
    movsd   c1_6(%rip), %xmm14
    mulsd   %xmm1, %xmm14
    xorpd   sign_mask128(%rip), %xmm14
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm14
    movsd   c1_3(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm10

    // k=3 plus
    movsd   eps(%rip), %xmm13
    addsd   %xmm7, %xmm13
    divsd   %xmm13, %xmm8
    movsd   one(%rip), %xmm14
    addsd   %xmm14, %xmm13
    movsd   gamma_plus_3(%rip), %xmm14
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm9

    // P3
    movsd   c1_3(%rip), %xmm14
    mulsd   %xmm2, %xmm14
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    addsd   %xmm15, %xmm14
    movsd   c1_6(%rip), %xmm15
    mulsd   %xmm4, %xmm15
    subsd   %xmm15, %xmm14
    mulsd   %xmm13, %xmm14
    addsd   %xmm14, %xmm10

    // u_plus
    divsd   %xmm9, %xmm10
    mulsd   %xmm15, %xmm10
    movsd   one(%rip), %xmm13
    subsd   %xmm15, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm10
    movsd   %xmm10, %xmm13

    // minus
    xorpd   %xmm11, %xmm11
    xorpd   %xmm12, %xmm12

    // k=1 minus
    movsd   eps(%rip), %xmm14
    addsd   %xmm5, %xmm14
    divsd   %xmm14, %xmm8
    movsd   one(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   gamma_minus_1(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm11

    // M1
    movsd   c1_6(%rip), %xmm13
    mulsd   %xmm0, %xmm13
    xorpd   sign_mask128(%rip), %xmm13
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm1, %xmm15
    addsd   %xmm15, %xmm13
    movsd   c1_3(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    // k=2 minus
    movsd   eps(%rip), %xmm14
    addsd   %xmm6, %xmm14
    divsd   %xmm14, %xmm8
    movsd   one(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   gamma_minus_2(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm11

    // M2
    movsd   c1_3(%rip), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   c5_6(%rip), %xmm15
    mulsd   %xmm2, %xmm15
    addsd   %xmm15, %xmm13
    movsd   c1_6(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    subsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    // k=3 minus
    movsd   eps(%rip), %xmm14
    addsd   %xmm7, %xmm14
    divsd   %xmm14, %xmm8
    movsd   one(%rip), %xmm15
    addsd   %xmm15, %xmm14
    movsd   gamma_minus_3(%rip), %xmm15
    mulsd   %xmm15, %xmm14
    addsd   %xmm14, %xmm11

    // M3
    movsd   c11_6(%rip), %xmm13
    mulsd   %xmm2, %xmm13
    movsd   c7_6(%rip), %xmm15
    mulsd   %xmm3, %xmm15
    subsd   %xmm15, %xmm13
    movsd   c1_3(%rip), %xmm15
    mulsd   %xmm4, %xmm15
    addsd   %xmm15, %xmm13
    mulsd   %xmm14, %xmm13
    addsd   %xmm13, %xmm12

    // u_minus
    divsd   %xmm11, %xmm12
    mulsd   %xmm15, %xmm12
    movsd   one(%rip), %xmm13
    subsd   %xmm15, %xmm13
    mulsd   %xmm2, %xmm13
    addsd   %xmm13, %xmm12
    movsd   %xmm12, %xmm14

    // Limiter
    movsd   %xmm13, %xmm0
    subsd   %xmm2, %xmm0
    movsd   %xmm2, %xmm1
    subsd   %xmm14, %xmm1
    mulsd   %xmm1, %xmm0
    ucomisd zero(%rip), %xmm0
    jbe     .Lset_q2_v6
    jmp     .Lstore_v6
.Lset_q2_v6:
    movsd   %xmm2, %xmm13
    movsd   %xmm2, %xmm14
.Lstore_v6:
    movsd   %xmm13, 48(%r10)
    movsd   %xmm14, 48(%r9)

    // Advance pointers
    addq    $56, %r8
    addq    $56, %r9
    addq    $56, %r10
    addq    $8, %r11
    decq    %rbx
    jmp     .Lcell_loop

.Lcell_loop_end:

    // Clamping loop for density (var 0) and pressure (var 4)
    movsd   (%rsp), %xmm13          // smalldens
    movsd   8(%rsp), %xmm14         // smallpres
    movq    16(%rsp), %r9           // qm_base
    movq    24(%rsp), %r10          // qp_base
    movq    %r12, %rbx              // n
.Lclamp_loop:
    testq   %rbx, %rbx
    jz      .Lclamp_end

    // density at offset 0
    movsd   (%r9), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, (%r9)
    movsd   (%r10), %xmm0
    maxsd   %xmm13, %xmm0
    movsd   %xmm0, (%r10)

    // pressure at offset 32
    movsd   32(%r9), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 32(%r9)
    movsd   32(%r10), %xmm0
    maxsd   %xmm14, %xmm0
    movsd   %xmm0, 32(%r10)

    addq    $56, %r9
    addq    $56, %r10
    decq    %rbx
    jmp     .Lclamp_loop
.Lclamp_end:

    // Epilogue
    addq    $40, %rsp
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spark_weno, .-spark_weno
