.section .rodata
.align 32
c_13_12:        .double 1.0833333333333333
c_1_4:          .double 0.25
c_1_6:          .double 0.16666666666666666
c_eps:          .double 1e-36
c_one:          .double 1.0
c_zero:         .double 0.0
c_d1_r:         .double 0.1
c_d2_r:         .double 0.6
c_d3_r:         .double 0.3
c_d1_l:         .double 0.3
c_d3_l:         .double 0.1
c_7:            .double 7.0
c_11:           .double 11.0
c_5:            .double 5.0
c_sign_mask:    .quad 0x8000000000000000, 0x8000000000000000
c_abs_mask:     .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments:
    // rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
    // xmm0 = smalldens, xmm1 = smallpres
    movq    %rdi, %rbx          // n
    movq    %rcx, %r12          // qm base
    movq    %r8,  %r13          // qp base
    // rsi = q, rdx = flat already in place

    // Initialize loop variables
    xorq    %r14, %r14          // i = 0
    movq    %rsi, %r15          // s0_base = q (cell -2 for i=0)
    movq    %r12, %r10          // qm_current = qm
    movq    %r13, %r11          // qp_current = qp

    // Main loop over cells i = 0 .. n-1
.cell_loop:
    // Load flat[i] into xmm2 (f)
    vmovsd  (%rdx,%r14,8), %xmm2

    // Inner loop over variables v = 0 .. 6
    xorq    %r9, %r9            // v = 0
.var_loop:
    // Load s0..s4 for variable v
    vmovsd  (%r15,%r9,8), %xmm3         // s0
    vmovsd  56(%r15,%r9,8), %xmm4       // s1
    vmovsd  112(%r15,%r9,8), %xmm5      // s2
    vmovsd  168(%r15,%r9,8), %xmm6      // s3
    vmovsd  224(%r15,%r9,8), %xmm7      // s4

    // ----- Compute b1, b2, b3 -----
    // b1 = 13/12*(s0 - 2*s1 + s2)^2 + 1/4*(s0 - 4*s1 + 3*s2)^2
    vmovsd  %xmm4, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8         // 2*s1
    vmovsd  %xmm3, %xmm9
    vsubsd  %xmm8, %xmm9, %xmm9         // s0 - 2*s1
    vaddsd  %xmm5, %xmm9, %xmm9         // t1 = s0 - 2*s1 + s2
    vmulsd  %xmm9, %xmm9, %xmm9
    vmulsd  %xmm9, c_13_12(%rip), %xmm9 // 13/12 * t1^2

    vmovsd  %xmm4, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8         // 2*s1
    vaddsd  %xmm8, %xmm8, %xmm8         // 4*s1
    vmovsd  %xmm3, %xmm10
    vsubsd  %xmm8, %xmm10, %xmm10       // s0 - 4*s1
    vmovsd  %xmm5, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8         // 2*s2
    vaddsd  %xmm5, %xmm8, %xmm8         // 3*s2
    vaddsd  %xmm8, %xmm10, %xmm10       // t2 = s0 - 4*s1 + 3*s2
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  %xmm10, c_1_4(%rip), %xmm10 // 1/4 * t2^2

    vaddsd  %xmm10, %xmm9, %xmm9        // b1 in xmm9

    // b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
    vmovsd  %xmm5, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8         // 2*s2
    vmovsd  %xmm4, %xmm10
    vsubsd  %xmm8, %xmm10, %xmm10       // s1 - 2*s2
    vaddsd  %xmm6, %xmm10, %xmm10       // t3 = s1 - 2*s2 + s3
    vmulsd  %xmm10, %xmm10, %xmm10
    vmulsd  %xmm10, c_13_12(%rip), %xmm10

    vmovsd  %xmm4, %xmm8
    vsubsd  %xmm6, %xmm8, %xmm8         // s1 - s3
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  %xmm8, c_1_4(%rip), %xmm8

    vaddsd  %xmm8, %xmm10, %xmm10       // b2 in xmm10

    // b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
    vmovsd  %xmm6, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8         // 2*s3
    vmovsd  %xmm5, %xmm11
    vsubsd  %xmm8, %xmm11, %xmm11       // s2 - 2*s3
    vaddsd  %xmm7, %xmm11, %xmm11       // t5 = s2 - 2*s3 + s4
    vmulsd  %xmm11, %xmm11, %xmm11
    vmulsd  %xmm11, c_13_12(%rip), %xmm11

    vmovsd  %xmm5, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8         // 2*s2
    vaddsd  %xmm5, %xmm8, %xmm8         // 3*s2
    vmovsd  %xmm6, %xmm12
    vaddsd  %xmm12, %xmm12, %xmm12      // 2*s3
    vaddsd  %xmm12, %xmm12, %xmm12      // 4*s3
    vsubsd  %xmm12, %xmm8, %xmm8        // 3*s2 - 4*s3
    vaddsd  %xmm7, %xmm8, %xmm8         // t6 = 3*s2 - 4*s3 + s4
    vmulsd  %xmm8, %xmm8, %xmm8
    vmulsd  %xmm8, c_1_4(%rip), %xmm8

    vaddsd  %xmm8, %xmm11, %xmm11       // b3 in xmm11

    // tau = |b1 - b3|
    vmovsd  %xmm9, %xmm8
    vsubsd  %xmm11, %xmm8, %xmm8
    vandpd  %xmm8, c_abs_mask(%rip), %xmm8   // tau in xmm8

    // ck = 1 + tau / (bk + eps)
    // c1
    vmovsd  %xmm9, %xmm12
    vaddsd  %xmm12, c_eps(%rip), %xmm12
    vmovsd  %xmm8, %xmm13
    vdivsd  %xmm12, %xmm13, %xmm13
    vaddsd  %xmm13, c_one(%rip), %xmm13    // c1 in xmm13

    // c2
    vmovsd  %xmm10, %xmm12
    vaddsd  %xmm12, c_eps(%rip), %xmm12
    vmovsd  %xmm8, %xmm14
    vdivsd  %xmm12, %xmm14, %xmm14
    vaddsd  %xmm14, c_one(%rip), %xmm14    // c2 in xmm14

    // c3
    vmovsd  %xmm11, %xmm12
    vaddsd  %xmm12, c_eps(%rip), %xmm12
    vmovsd  %xmm8, %xmm15
    vdivsd  %xmm12, %xmm15, %xmm15
    vaddsd  %xmm15, c_one(%rip), %xmm15    // c3 in xmm15

    // Save c1, c2, c3 for left face (they will be overwritten by right face)
    vmovsd  %xmm13, %xmm9    // c1_save
    vmovsd  %xmm14, %xmm10   // c2_save
    vmovsd  %xmm15, %xmm11   // c3_save

    // ----- Right face reconstruction -----
    // ak = dk * ck
    vmulsd  %xmm13, c_d1_r(%rip), %xmm13   // a1
    vmulsd  %xmm14, c_d2_r(%rip), %xmm14   // a2
    vmulsd  %xmm15, c_d3_r(%rip), %xmm15   // a3

    // sum_a = a1 + a2 + a3
    vmovsd  %xmm13, %xmm8
    vaddsd  %xmm14, %xmm8, %xmm8
    vaddsd  %xmm15, %xmm8, %xmm8           // sum_a in xmm8

    // wk = ak / sum_a
    vdivsd  %xmm8, %xmm13, %xmm13          // w1
    vdivsd  %xmm8, %xmm14, %xmm14          // w2
    vdivsd  %xmm8, %xmm15, %xmm15          // w3

    // r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6
    // term1
    vmovsd  %xmm3, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8            // 2*s0
    vmovsd  %xmm4, %xmm12
    vmulsd  %xmm12, c_7(%rip), %xmm12      // 7*s1
    vsubsd  %xmm12, %xmm8, %xmm8
    vmovsd  %xmm5, %xmm12
    vmulsd  %xmm12, c_11(%rip), %xmm12     // 11*s2
    vaddsd  %xmm12, %xmm8, %xmm8
    vmulsd  %xmm8, c_1_6(%rip), %xmm8
    vmulsd  %xmm13, %xmm8, %xmm8           // w1 * term1

    // term2
    vmovsd  %xmm4, %xmm12
    vxorpd  %xmm12, c_sign_mask(%rip), %xmm12  // -s1
    vmovsd  %xmm5, %xmm13
    vmulsd  %xmm13, c_5(%rip), %xmm13      // 5*s2
    vaddsd  %xmm13, %xmm12, %xmm12
    vmovsd  %xmm6, %xmm13
    vaddsd  %xmm13, %xmm13, %xmm13         // 2*s3
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm12, c_1_6(%rip), %xmm12
    vmulsd  %xmm14, %xmm12, %xmm12         // w2 * term2
    vaddsd  %xmm12, %xmm8, %xmm8

    // term3
    vmovsd  %xmm5, %xmm12
    vaddsd  %xmm12, %xmm12, %xmm12         // 2*s2
    vmovsd  %xmm6, %xmm13
    vmulsd  %xmm13, c_5(%rip), %xmm13      // 5*s3
    vaddsd  %xmm13, %xmm12, %xmm12
    vmovsd  %xmm7, %xmm13
    vxorpd  %xmm13, c_sign_mask(%rip), %xmm13  // -s4
    vaddsd  %xmm13, %xmm12, %xmm12
    vmulsd  %xmm12, c_1_6(%rip), %xmm12
    vmulsd  %xmm15, %xmm12, %xmm12         // w3 * term3
    vaddsd  %xmm12, %xmm8, %xmm8           // r in xmm8

    // ----- Left face reconstruction -----
    // Use saved c1, c2, c3 in xmm9, xmm10, xmm11
    // ak = dk * ck (left weights)
    vmulsd  %xmm9, c_d1_l(%rip), %xmm12    // a1_l
    vmulsd  %xmm10, c_d2_r(%rip), %xmm13   // a2_l (d2_l = d2_r)
    vmulsd  %xmm11, c_d3_l(%rip), %xmm14   // a3_l

    // sum_a_l
    vmovsd  %xmm12, %xmm15
    vaddsd  %xmm13, %xmm15, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15         // sum_a_l in xmm15

    // wk_l = ak_l / sum_a_l
    vdivsd  %xmm15, %xmm12, %xmm12         // w1_l
    vdivsd  %xmm15, %xmm13, %xmm13         // w2_l
    vdivsd  %xmm15, %xmm14, %xmm14         // w3_l

    // l = w1_l*(-s0 + 5*s1 + 2*s2)/6 + w2_l*(2*s1 + 5*s2 - s3)/6 + w3_l*(11*s2 - 7*s3 + 2*s4)/6
    // term1_l
    vmovsd  %xmm3, %xmm15
    vxorpd  %xmm15, c_sign_mask(%rip), %xmm15  // -s0
    vmovsd  %xmm4, %xmm8
    vmulsd  %xmm8, c_5(%rip), %xmm8        // 5*s1
    vaddsd  %xmm8, %xmm15, %xmm15
    vmovsd  %xmm5, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8            // 2*s2
    vaddsd  %xmm8, %xmm15, %xmm15
    vmulsd  %xmm15, c_1_6(%rip), %xmm15
    vmulsd  %xmm12, %xmm15, %xmm15         // w1_l * term1_l

    // term2_l
    vmovsd  %xmm4, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8            // 2*s1
    vmovsd  %xmm5, %xmm9
    vmulsd  %xmm9, c_5(%rip), %xmm9        // 5*s2
    vaddsd  %xmm9, %xmm8, %xmm8
    vmovsd  %xmm6, %xmm9
    vxorpd  %xmm9, c_sign_mask(%rip), %xmm9  // -s3
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm8, c_1_6(%rip), %xmm8
    vmulsd  %xmm13, %xmm8, %xmm8           // w2_l * term2_l
    vaddsd  %xmm8, %xmm15, %xmm15

    // term3_l
    vmovsd  %xmm5, %xmm8
    vmulsd  %xmm8, c_11(%rip), %xmm8       // 11*s2
    vmovsd  %xmm6, %xmm9
    vmulsd  %xmm9, c_7(%rip), %xmm9        // 7*s3
    vsubsd  %xmm9, %xmm8, %xmm8
    vmovsd  %xmm7, %xmm9
    vaddsd  %xmm9, %xmm9, %xmm9            // 2*s4
    vaddsd  %xmm9, %xmm8, %xmm8
    vmulsd  %xmm8, c_1_6(%rip), %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8           // w3_l * term3_l
    vaddsd  %xmm8, %xmm15, %xmm15          // l in xmm15

    // ----- Blend with flat factor f (xmm2) -----
    // r = f*r + (1-f)*s2
    // l = f*l + (1-f)*s2
    vmovsd  c_one(%rip), %xmm9
    vsubsd  %xmm2, %xmm9, %xmm9            // 1-f in xmm9

    vmulsd  %xmm2, %xmm8, %xmm8            // f*r
    vmulsd  %xmm9, %xmm5, %xmm10           // (1-f)*s2
    vaddsd  %xmm10, %xmm8, %xmm8           // r blended

    vmulsd  %xmm2, %xmm15, %xmm15          // f*l
    vmulsd  %xmm9, %xmm5, %xmm10           // (1-f)*s2
    vaddsd  %xmm10, %xmm15, %xmm15         // l blended

    // ----- Monotonicity fix -----
    // if (r - s2) * (s2 - l) <= 0 then r = s2, l = s2
    vmovsd  %xmm8, %xmm10
    vsubsd  %xmm5, %xmm10, %xmm10          // r - s2
    vmovsd  %xmm5, %xmm11
    vsubsd  %xmm15, %xmm11, %xmm11         // s2 - l
    vmulsd  %xmm11, %xmm10, %xmm10         // product
    vcmpsd  $0x02, c_zero(%rip), %xmm10, %xmm10  // LE mask in xmm10 (low 64 bits all 1s if product <= 0)
    vmovapd %xmm10, %xmm0                  // move mask to xmm0 for vblendvpd
    vblendvpd %xmm5, %xmm8, %xmm8          // r = mask ? s2 : r
    vblendvpd %xmm5, %xmm15, %xmm15        // l = mask ? s2 : l

    // ----- Density / Pressure floor -----
    // v=0 (density): max with smalldens (xmm0)
    // v=4 (pressure): max with smallpres (xmm1)
    cmpq    $0, %r9
    je      .density_fix
    cmpq    $4, %r9
    je      .pressure_fix
    jmp     .store_results

.density_fix:
    vmaxsd  %xmm0, %xmm8, %xmm8
    vmaxsd  %xmm0, %xmm15, %xmm15
    jmp     .store_results

.pressure_fix:
    vmaxsd  %xmm1, %xmm8, %xmm8
    vmaxsd  %xmm1, %xmm15, %xmm15

.store_results:
    // Store l to qm, r to qp
    // qm_current = r10, qp_current = r11, variable offset = 8*v
    vmovsd  %xmm15, (%r10,%r9,8)   // l to qm
    vmovsd  %xmm8,  (%r11,%r9,8)   // r to qp

    // Next variable
    incq    %r9
    cmpq    $7, %r9
    jne     .var_loop

    // Next cell
    addq    $56, %r15       // s0_base += 56
    addq    $56, %r10       // qm_current += 56
    addq    $56, %r11       // qp_current += 56
    incq    %r14
    cmpq    %rbx, %r14
    jne     .cell_loop

    // Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spark_weno, .-spark_weno
