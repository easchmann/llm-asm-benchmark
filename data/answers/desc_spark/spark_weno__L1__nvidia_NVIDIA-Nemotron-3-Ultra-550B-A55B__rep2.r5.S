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
c_sign_mask:    .quad 0x8000000000000000
c_abs_mask:     .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_weno
.type spark_weno, @function
spark_weno:
    // Save callee-saved general registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Save callee-saved XMM registers (XMM6-XMM15) and smalldens
    // Stack alignment: after 5 pushes, RSP is 16-byte aligned.
    // Allocate 10*16 = 160 bytes for XMM6-XMM15 + 8 bytes for smalldens = 168 bytes (multiple of 8, but 168 % 16 = 8).
    // To keep 16-byte alignment for VMOVAPD, allocate 176 bytes (160 + 16).
    subq    $176, %rsp
    vmovapd %xmm6,  (%rsp)
    vmovapd %xmm7,  16(%rsp)
    vmovapd %xmm8,  32(%rsp)
    vmovapd %xmm9,  48(%rsp)
    vmovapd %xmm10, 64(%rsp)
    vmovapd %xmm11, 80(%rsp)
    vmovapd %xmm12, 96(%rsp)
    vmovapd %xmm13, 112(%rsp)
    vmovapd %xmm14, 128(%rsp)
    vmovapd %xmm15, 144(%rsp)
    vmovsd  %xmm0,  160(%rsp)          // save smalldens
    // xmm1 (smallpres) is kept in xmm1 throughout (volatile but we don't overwrite it)

    // Arguments:
    // rdi = n, rsi = q, rdx = flat, rcx = qm, r8 = qp
    // xmm1 = smallpres (already)
    movq    %rdi, %rbx          // n
    movq    %rsi, %r15          // s0_base = q (cell -2 for i=0)
    movq    %rcx, %r12          // qm base
    movq    %r8,  %r13          // qp base
    // rdx = flat already in place

    // Initialize loop variables
    xorq    %r14, %r14          // i = 0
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
    vmovapd %xmm4, %xmm8
    vaddsd  %xmm8, %xmm8, %xmm8         // 2*s1
    vsubsd  %xmm8, %xmm3, %xmm8         // s0 - 2*s1
    vaddsd  %xmm5, %xmm8, %xmm8         // t1 = s0 - 2*s1 + s2
    vmulsd  %xmm8, %xmm8, %xmm8
    vmovsd  c_13_12(%rip), %xmm9
    vmulsd  %xmm9, %xmm8, %xmm8         // 13/12 * t1^2

    vmovapd %xmm4, %xmm9
    vaddsd  %xmm9, %xmm9, %xmm9         // 2*s1
    vaddsd  %xmm9, %xmm9, %xmm9         // 4*s1
    vsubsd  %xmm9, %xmm3, %xmm9         // s0 - 4*s1
    vmovapd %xmm5, %xmm10
    vaddsd  %xmm10, %xmm10, %xmm10      // 2*s2
    vaddsd  %xmm5, %xmm10, %xmm10       // 3*s2
    vaddsd  %xmm10, %xmm9, %xmm9        // t2 = s0 - 4*s1 + 3*s2
    vmulsd  %xmm9, %xmm9, %xmm9
    vmovsd  c_1_4(%rip), %xmm10
    vmulsd  %xmm10, %xmm9, %xmm9        // 1/4 * t2^2

    vaddsd  %xmm9, %xmm8, %xmm8         // b1 in xmm8

    // b2 = 13/12*(s1 - 2*s2 + s3)^2 + 1/4*(s1 - s3)^2
    vmovapd %xmm5, %xmm9
    vaddsd  %xmm9, %xmm9, %xmm9         // 2*s2
    vsubsd  %xmm9, %xmm4, %xmm9         // s1 - 2*s2
    vaddsd  %xmm6, %xmm9, %xmm9         // t3 = s1 - 2*s2 + s3
    vmulsd  %xmm9, %xmm9, %xmm9
    vmovsd  c_13_12(%rip), %xmm10
    vmulsd  %xmm10, %xmm9, %xmm9        // 13/12 * t3^2

    vmovapd %xmm4, %xmm10
    vsubsd  %xmm6, %xmm10, %xmm10       // s1 - s3
    vmulsd  %xmm10, %xmm10, %xmm10
    vmovsd  c_1_4(%rip), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm10      // 1/4 * (s1-s3)^2

    vaddsd  %xmm10, %xmm9, %xmm9        // b2 in xmm9

    // b3 = 13/12*(s2 - 2*s3 + s4)^2 + 1/4*(3*s2 - 4*s3 + s4)^2
    vmovapd %xmm6, %xmm10
    vaddsd  %xmm10, %xmm10, %xmm10      // 2*s3
    vsubsd  %xmm10, %xmm5, %xmm10       // s2 - 2*s3
    vaddsd  %xmm7, %xmm10, %xmm10       // t5 = s2 - 2*s3 + s4
    vmulsd  %xmm10, %xmm10, %xmm10
    vmovsd  c_13_12(%rip), %xmm11
    vmulsd  %xmm11, %xmm10, %xmm10      // 13/12 * t5^2

    vmovapd %xmm5, %xmm11
    vaddsd  %xmm11, %xmm11, %xmm11      // 2*s2
    vaddsd  %xmm5, %xmm11, %xmm11       // 3*s2
    vmovapd %xmm6, %xmm12
    vaddsd  %xmm12, %xmm12, %xmm12      // 2*s3
    vaddsd  %xmm12, %xmm12, %xmm12      // 4*s3
    vsubsd  %xmm12, %xmm11, %xmm11      // 3*s2 - 4*s3
    vaddsd  %xmm7, %xmm11, %xmm11       // t6 = 3*s2 - 4*s3 + s4
    vmulsd  %xmm11, %xmm11, %xmm11
    vmovsd  c_1_4(%rip), %xmm12
    vmulsd  %xmm12, %xmm11, %xmm11      // 1/4 * t6^2

    vaddsd  %xmm11, %xmm10, %xmm10      // b3 in xmm10

    // tau = |b1 - b3|
    vmovapd %xmm8, %xmm11
    vsubsd  %xmm10, %xmm11, %xmm11      // b1 - b3
    vmovsd  c_abs_mask(%rip), %xmm12
    vandpd  %xmm12, %xmm11, %xmm11      // tau in xmm11

    // ck = 1 + tau / (bk + eps)
    // c1
    vmovapd %xmm8, %xmm12
    vmovsd  c_eps(%rip), %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12      // b1 + eps
    vdivsd  %xmm12, %xmm11, %xmm12      // tau / (b1 + eps)
    vmovsd  c_one(%rip), %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12      // c1 in xmm12

    // c2
    vmovapd %xmm9, %xmm13
    vmovsd  c_eps(%rip), %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13      // b2 + eps
    vdivsd  %xmm13, %xmm11, %xmm13      // tau / (b2 + eps)
    vmovsd  c_one(%rip), %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13      // c2 in xmm13

    // c3
    vmovapd %xmm10, %xmm14
    vmovsd  c_eps(%rip), %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14      // b3 + eps
    vdivsd  %xmm14, %xmm11, %xmm14      // tau / (b3 + eps)
    vmovsd  c_one(%rip), %xmm15
    vaddsd  %xmm15, %xmm14, %xmm14      // c3 in xmm14

    // Save c1, c2, c3 for left face in xmm8, xmm9, xmm10
    vmovapd %xmm12, %xmm8    // c1_save
    vmovapd %xmm13, %xmm9    // c2_save
    vmovapd %xmm14, %xmm10   // c3_save

    // ----- Right face reconstruction -----
    // ak = dk * ck (using xmm12, xmm13, xmm14 for a1,a2,a3 then w1,w2,w3)
    vmovsd  c_d1_r(%rip), %xmm11
    vmulsd  %xmm11, %xmm12, %xmm12   // a1 = 0.1 * c1
    vmovsd  c_d2_r(%rip), %xmm11
    vmulsd  %xmm11, %xmm13, %xmm13   // a2 = 0.6 * c2
    vmovsd  c_d3_r(%rip), %xmm11
    vmulsd  %xmm11, %xmm14, %xmm14   // a3 = 0.3 * c3

    // sum_a = a1 + a2 + a3
    vmovapd %xmm12, %xmm11
    vaddsd  %xmm13, %xmm11, %xmm11
    vaddsd  %xmm14, %xmm11, %xmm11   // sum_a in xmm11

    // wk = ak / sum_a
    vdivsd  %xmm11, %xmm12, %xmm12   // w1
    vdivsd  %xmm11, %xmm13, %xmm13   // w2
    vdivsd  %xmm11, %xmm14, %xmm14   // w3

    // r = w1*(2*s0 - 7*s1 + 11*s2)/6 + w2*(-s1 + 5*s2 + 2*s3)/6 + w3*(2*s2 + 5*s3 - s4)/6
    // term1
    vmovapd %xmm3, %xmm11
    vaddsd  %xmm11, %xmm11, %xmm11   // 2*s0
    vmovapd %xmm4, %xmm15
    vmovsd  c_7(%rip), %xmm11
    vmulsd  %xmm11, %xmm15, %xmm15   // 7*s1
    vsubsd  %xmm15, %xmm11, %xmm11   // 2*s0 - 7*s1
    vmovapd %xmm5, %xmm15
    vmovsd  c_11(%rip), %xmm11
    vmulsd  %xmm11, %xmm15, %xmm15   // 11*s2
    vaddsd  %xmm15, %xmm11, %xmm11   // 2*s0 -7*s1 +11*s2
    vmovsd  c_1_6(%rip), %xmm15
    vmulsd  %xmm15, %xmm11, %xmm11   // /6
    vmulsd  %xmm12, %xmm11, %xmm11   // w1 * term1

    // term2
    vmovapd %xmm4, %xmm15
    vmovsd  c_sign_mask(%rip), %xmm11
    vxorpd  %xmm11, %xmm15, %xmm15   // -s1
    vmovapd %xmm5, %xmm11
    vmovsd  c_5(%rip), %xmm15
    vmulsd  %xmm15, %xmm11, %xmm11   // 5*s2
    vaddsd  %xmm11, %xmm15, %xmm15
    vmovapd %xmm6, %xmm11
    vaddsd  %xmm11, %xmm11, %xmm11   // 2*s3
    vaddsd  %xmm11, %xmm15, %xmm15
    vmovsd  c_1_6(%rip), %xmm11
    vmulsd  %xmm11, %xmm15, %xmm15   // /6
    vmulsd  %xmm13, %xmm15, %xmm15   // w2 * term2
    vaddsd  %xmm15, %xmm11, %xmm11   // accumulate in xmm11

    // term3
    vmovapd %xmm5, %xmm15
    vaddsd  %xmm15, %xmm15, %xmm15   // 2*s2
    vmovapd %xmm6, %xmm11
    vmovsd  c_5(%rip), %xmm15
    vmulsd  %xmm15, %xmm11, %xmm11   // 5*s3
    vaddsd  %xmm11, %xmm15, %xmm15
    vmovapd %xmm7, %xmm11
    vmovsd  c_sign_mask(%rip), %xmm15
    vxorpd  %xmm15, %xmm11, %xmm11   // -s4
    vaddsd  %xmm11, %xmm15, %xmm15
    vmovsd  c_1_6(%rip), %xmm11
    vmulsd  %xmm11, %xmm15, %xmm15   // /6
    vmulsd  %xmm14, %xmm15, %xmm15   // w3 * term3
    vaddsd  %xmm15, %xmm11, %xmm11   // r in xmm11

    // ----- Left face reconstruction -----
    // Use saved c1, c2, c3 in xmm8, xmm9, xmm10
    // ak = dk * ck (left weights)
    vmovsd  c_d1_l(%rip), %xmm12
    vmulsd  %xmm12, %xmm8, %xmm12    // a1_l = 0.3 * c1
    vmovsd  c_d2_r(%rip), %xmm12     // 0.6
    vmulsd  %xmm12, %xmm9, %xmm13    // a2_l = 0.6 * c2
    vmovsd  c_d3_l(%rip), %xmm12
    vmulsd  %xmm12, %xmm10, %xmm14   // a3_l = 0.1 * c3

    // sum_a_l
    vmovapd %xmm12, %xmm15
    vaddsd  %xmm13, %xmm15, %xmm15
    vaddsd  %xmm14, %xmm15, %xmm15   // sum_a_l in xmm15

    // wk_l = ak_l / sum_a_l
    vdivsd  %xmm15, %xmm12, %xmm12   // w1_l
    vdivsd  %xmm15, %xmm13, %xmm13   // w2_l
    vdivsd  %xmm15, %xmm14, %xmm14   // w3_l

    // l = w1_l*(-s0 + 5*s1 + 2*s2)/6 + w2_l*(2*s1 + 5*s2 - s3)/6 + w3_l*(11*s2 - 7*s3 + 2*s4)/6
    // term1_l
    vmovapd %xmm3, %xmm15
    vmovsd  c_sign_mask(%rip), %xmm11
    vxorpd  %xmm11, %xmm15, %xmm15   // -s0
    vmovapd %xmm4, %xmm11
    vmovsd  c_5(%rip), %xmm15
    vmulsd  %xmm15, %xmm11, %xmm11   // 5*s1
    vaddsd  %xmm11, %xmm15, %xmm15
    vmovapd %xmm5, %xmm11
    vaddsd  %xmm11, %xmm11, %xmm11   // 2*s2
    vaddsd  %xmm11, %xmm15, %xmm15
    vmovsd  c_1_6(%rip), %xmm11
    vmulsd  %xmm11, %xmm15, %xmm15   // /6
    vmulsd  %xmm12, %xmm15, %xmm15   // w1_l * term1_l

    // term2_l
    vmovapd %xmm4, %xmm11
    vaddsd  %xmm11, %xmm11, %xmm11   // 2*s1
    vmovapd %xmm5, %xmm15
    vmovsd  c_5(%rip), %xmm11
    vmulsd  %xmm11, %xmm15, %xmm15   // 5*s2
    vaddsd  %xmm15, %xmm11, %xmm11
    vmovapd %xmm6, %xmm15
    vmovsd  c_sign_mask(%rip), %xmm15
    vxorpd  %xmm15, %xmm15, %xmm15   // -s3
    vaddsd  %xmm15, %xmm11, %xmm11
    vmovsd  c_1_6(%rip), %xmm15
    vmulsd  %xmm15, %xmm11, %xmm11   // /6
    vmulsd  %xmm13, %xmm11, %xmm11   // w2_l * term2_l
    vaddsd  %xmm11, %xmm15, %xmm15   // accumulate in xmm15

    // term3_l
    vmovapd %xmm5, %xmm11
    vmovsd  c_11(%rip), %xmm15
    vmulsd  %xmm15, %xmm11, %xmm11   // 11*s2
    vmovapd %xmm6, %xmm15
    vmovsd  c_7(%rip), %xmm15
    vmulsd  %xmm15, %xmm15, %xmm15   // 7*s3
    vsubsd  %xmm15, %xmm11, %xmm11
    vmovapd %xmm7, %xmm15
    vaddsd  %xmm15, %xmm15, %xmm15   // 2*s4
    vaddsd  %xmm15, %xmm11, %xmm11
    vmovsd  c_1_6(%rip), %xmm15
    vmulsd  %xmm15, %xmm11, %xmm11   // /6
    vmulsd  %xmm14, %xmm11, %xmm11   // w3_l * term3_l
    vaddsd  %xmm11, %xmm15, %xmm15   // l in xmm15

    // ----- Blend with flat factor f (xmm2) -----
    // r = f*r + (1-f)*s2
    // l = f*l + (1-f)*s2
    vmovapd %xmm11, %xmm8            // r in xmm8 (was in xmm11)
    vmovsd  c_one(%rip), %xmm9
    vsubsd  %xmm2, %xmm9, %xmm9      // 1-f in xmm9

    vmulsd  %xmm2, %xmm8, %xmm8      // f*r
    vmovapd %xmm5, %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10    // (1-f)*s2
    vaddsd  %xmm10, %xmm8, %xmm8     // r blended

    vmulsd  %xmm2, %xmm15, %xmm15    // f*l
    vmovapd %xmm5, %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10    // (1-f)*s2
    vaddsd  %xmm10, %xmm15, %xmm15   // l blended

    // ----- Monotonicity fix -----
    // if (r - s2) * (s2 - l) <= 0 then r = s2, l = s2
    vmovapd %xmm8, %xmm10
    vsubsd  %xmm5, %xmm10, %xmm10    // r - s2
    vmovapd %xmm5, %xmm11
    vsubsd  %xmm15, %xmm11, %xmm11   // s2 - l
    vmulsd  %xmm11, %xmm10, %xmm10   // product
    vmovsd  c_zero(%rip), %xmm11
    vcmpsd  $2, %xmm11, %xmm10, %xmm0  // LE mask (product <= 0) -> mask in xmm0
    // vblendvpd mask, src2, src1, dest  (select src1 if mask bit=1)
    // We want: if mask=1 -> s2 (xmm5), else keep r (xmm8) / l (xmm15)
    vblendvpd %xmm0, %xmm8, %xmm5, %xmm8       // xmm8 = blend(r, s2, mask)
    vblendvpd %xmm0, %xmm15, %xmm5, %xmm15     // xmm15 = blend(l, s2, mask)

    // ----- Density / Pressure floor -----
    // v=0 (density): max with smalldens (saved at 160(%rsp))
    // v=4 (pressure): max with smallpres (in xmm1)
    cmpq    $0, %r9
    je      .density_fix
    cmpq    $4, %r9
    je      .pressure_fix
    jmp     .store_results

.density_fix:
    vmovsd  160(%rsp), %xmm0       // reload smalldens
    vmaxsd  %xmm0, %xmm8, %xmm8
    vmaxsd  %xmm0, %xmm15, %xmm15
    jmp     .store_results

.pressure_fix:
    vmaxsd  %xmm1, %xmm8, %xmm8
    vmaxsd  %xmm1, %xmm15, %xmm15

.store_results:
    // Store l to qm, r to qp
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

    // Epilogue: restore XMM6-XMM15 and smalldens (though smalldens not needed)
    vmovapd 144(%rsp), %xmm15
    vmovapd 128(%rsp), %xmm14
    vmovapd 112(%rsp), %xmm13
    vmovapd 96(%rsp),  %xmm12
    vmovapd 80(%rsp),  %xmm11
    vmovapd 64(%rsp),  %xmm10
    vmovapd 48(%rsp),  %xmm9
    vmovapd 32(%rsp),  %xmm8
    vmovapd 16(%rsp),  %xmm7
    vmovapd (%rsp),    %xmm6
    addq    $176, %rsp

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size spark_weno, .-spark_weno
