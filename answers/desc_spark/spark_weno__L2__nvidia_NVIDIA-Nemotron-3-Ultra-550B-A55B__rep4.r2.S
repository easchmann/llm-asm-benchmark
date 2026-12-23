/* spark_weno.S - WENO-Z reconstruction for 7 variables per cell
 * Uses AVX2 (256-bit) for first 4 variables, reuses same code for next 3 variables with padding.
 * System V AMD64 ABI, GNU assembler, AT&T syntax.
 */

.section .rodata
/* Scalar constants for broadcasting */
.LC_c1_3:         .double 0.3333333333333333
.LC_c7_6:         .double 1.1666666666666667
.LC_c11_6:        .double 1.8333333333333333
.LC_c1_6:         .double 0.16666666666666666
.LC_c5_6:         .double 0.8333333333333334
.LC_c13_12:       .double 1.0833333333333333
.LC_c1_4:         .double 0.25
.LC_c2:           .double 2.0
.LC_c3:           .double 3.0
.LC_c4:           .double 4.0
.LC_eps:          .double 1e-36
.LC_one:          .double 1.0
.LC_gamma_plus1:  .double 0.1
.LC_gamma_plus2:  .double 0.6
.LC_gamma_plus3:  .double 0.3
.LC_gamma_minus1: .double 0.3
.LC_gamma_minus2: .double 0.6
.LC_gamma_minus3: .double 0.1
.LC_signbit:      .double -0.0

/* 256-bit constant for absolute value mask (clear sign bit) */
.LC_absmask256:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff

/* Stack frame offsets (relative to %rsp after allocation) */
.set OMEGA_PLUS,  0
.set OMEGA_MINUS, 96

/* Macro to perform WENO reconstruction for one group of 4 variables.
 * Arguments:
 *   \load_off  - byte offset from base_q (r11) for first variable of group
 *   \store_off - byte offset from qm_ptr/qp_ptr (r12/r13) for storing results
 *   \floor_xmm - xmm register holding floor value for lane 0 (rho or pressure)
 */
.macro DO_GROUP load_off store_off floor_xmm
    /* Load q values for cells i-2 .. i+2 (5 vectors) */
    vmovupd \load_off(%r11), %ymm2
    vmovupd \load_off+56(%r11), %ymm3
    vmovupd \load_off+112(%r11), %ymm4
    vmovupd \load_off+168(%r11), %ymm5
    vmovupd \load_off+224(%r11), %ymm6

    /* beta1 = 13/12*(q_i2 - 2q_i1 + q_i)^2 + 1/4*(q_i2 - 4q_i1 + 3q_i)^2 */
    vbroadcastsd .LC_c2(%rip), %ymm15
    vmulpd %ymm3, %ymm15, %ymm15
    vsubpd %ymm15, %ymm2, %ymm15
    vaddpd %ymm4, %ymm15, %ymm15
    vmulpd %ymm15, %ymm15, %ymm15
    vbroadcastsd .LC_c13_12(%rip), %ymm7
    vmulpd %ymm15, %ymm7, %ymm7

    vbroadcastsd .LC_c4(%rip), %ymm15
    vmulpd %ymm3, %ymm15, %ymm15
    vsubpd %ymm15, %ymm2, %ymm15
    vbroadcastsd .LC_c3(%rip), %ymm14
    vmulpd %ymm4, %ymm14, %ymm14
    vaddpd %ymm14, %ymm15, %ymm15
    vmulpd %ymm15, %ymm15, %ymm15
    vbroadcastsd .LC_c1_4(%rip), %ymm14
    vmulpd %ymm15, %ymm14, %ymm14
    vaddpd %ymm14, %ymm7, %ymm7

    /* beta2 = 13/12*(q_i1 - 2q_i + q_ip1)^2 + 1/4*(q_i1 - q_ip1)^2 */
    vbroadcastsd .LC_c2(%rip), %ymm15
    vmulpd %ymm4, %ymm15, %ymm15
    vsubpd %ymm15, %ymm3, %ymm15
    vaddpd %ymm5, %ymm15, %ymm15
    vmulpd %ymm15, %ymm15, %ymm15
    vbroadcastsd .LC_c13_12(%rip), %ymm8
    vmulpd %ymm15, %ymm8, %ymm8

    vsubpd %ymm5, %ymm3, %ymm15
    vmulpd %ymm15, %ymm15, %ymm15
    vbroadcastsd .LC_c1_4(%rip), %ymm14
    vmulpd %ymm15, %ymm14, %ymm14
    vaddpd %ymm14, %ymm8, %ymm8

    /* beta3 = 13/12*(q_i - 2q_ip1 + q_ip2)^2 + 1/4*(3q_i - 4q_ip1 + q_ip2)^2 */
    vbroadcastsd .LC_c2(%rip), %ymm15
    vmulpd %ymm5, %ymm15, %ymm15
    vsubpd %ymm15, %ymm4, %ymm15
    vaddpd %ymm6, %ymm15, %ymm15
    vmulpd %ymm15, %ymm15, %ymm15
    vbroadcastsd .LC_c13_12(%rip), %ymm9
    vmulpd %ymm15, %ymm9, %ymm9

    vbroadcastsd .LC_c3(%rip), %ymm15
    vmulpd %ymm4, %ymm15, %ymm15
    vbroadcastsd .LC_c4(%rip), %ymm14
    vmulpd %ymm5, %ymm14, %ymm14
    vsubpd %ymm14, %ymm15, %ymm15
    vaddpd %ymm6, %ymm15, %ymm15
    vmulpd %ymm15, %ymm15, %ymm15
    vbroadcastsd .LC_c1_4(%rip), %ymm14
    vmulpd %ymm15, %ymm14, %ymm14
    vaddpd %ymm14, %ymm9, %ymm9

    /* tau5 = |beta1 - beta3| */
    vsubpd %ymm9, %ymm7, %ymm10
    vmovapd .LC_absmask256(%rip), %ymm15
    vandpd %ymm15, %ymm10, %ymm10

    /* Compute omegas for plus (right face) */
    vxorpd %ymm11, %ymm11, %ymm11          /* sum = 0 */
    /* k=1 */
    vbroadcastsd .LC_eps(%rip), %ymm14
    vaddpd %ymm7, %ymm14, %ymm14
    vdivpd %ymm14, %ymm10, %ymm14
    vbroadcastsd .LC_one(%rip), %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_gamma_plus1(%rip), %ymm15
    vmulpd %ymm15, %ymm14, %ymm14          /* alpha1 */
    vaddpd %ymm14, %ymm11, %ymm11
    vmovapd %ymm14, %ymm7                  /* save alpha1 in ymm7 */
    /* k=2 */
    vbroadcastsd .LC_eps(%rip), %ymm14
    vaddpd %ymm8, %ymm14, %ymm14
    vdivpd %ymm14, %ymm10, %ymm14
    vbroadcastsd .LC_one(%rip), %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_gamma_plus2(%rip), %ymm15
    vmulpd %ymm15, %ymm14, %ymm14          /* alpha2 */
    vaddpd %ymm14, %ymm11, %ymm11
    vmovapd %ymm14, %ymm8                  /* save alpha2 in ymm8 */
    /* k=3 */
    vbroadcastsd .LC_eps(%rip), %ymm14
    vaddpd %ymm9, %ymm14, %ymm14
    vdivpd %ymm14, %ymm10, %ymm14
    vbroadcastsd .LC_one(%rip), %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_gamma_plus3(%rip), %ymm15
    vmulpd %ymm15, %ymm14, %ymm14          /* alpha3 */
    vaddpd %ymm14, %ymm11, %ymm11
    vmovapd %ymm14, %ymm9                  /* save alpha3 in ymm9 */
    /* omegas = alpha / sum */
    vdivpd %ymm11, %ymm7, %ymm14
    vmovupd %ymm14, OMEGA_PLUS(%rsp)
    vdivpd %ymm11, %ymm8, %ymm14
    vmovupd %ymm14, OMEGA_PLUS+32(%rsp)
    vdivpd %ymm11, %ymm9, %ymm14
    vmovupd %ymm14, OMEGA_PLUS+64(%rsp)

    /* Compute omegas for minus (left face) */
    vxorpd %ymm11, %ymm11, %ymm11
    /* k=1 */
    vbroadcastsd .LC_eps(%rip), %ymm14
    vaddpd %ymm7, %ymm14, %ymm14
    vdivpd %ymm14, %ymm10, %ymm14
    vbroadcastsd .LC_one(%rip), %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_gamma_minus1(%rip), %ymm15
    vmulpd %ymm15, %ymm14, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    vmovapd %ymm14, %ymm7
    /* k=2 */
    vbroadcastsd .LC_eps(%rip), %ymm14
    vaddpd %ymm8, %ymm14, %ymm14
    vdivpd %ymm14, %ymm10, %ymm14
    vbroadcastsd .LC_one(%rip), %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_gamma_minus2(%rip), %ymm15
    vmulpd %ymm15, %ymm14, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    vmovapd %ymm14, %ymm8
    /* k=3 */
    vbroadcastsd .LC_eps(%rip), %ymm14
    vaddpd %ymm9, %ymm14, %ymm14
    vdivpd %ymm14, %ymm10, %ymm14
    vbroadcastsd .LC_one(%rip), %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_gamma_minus3(%rip), %ymm15
    vmulpd %ymm15, %ymm14, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    vmovapd %ymm14, %ymm9
    /* omegas = alpha / sum */
    vdivpd %ymm11, %ymm7, %ymm14
    vmovupd %ymm14, OMEGA_MINUS(%rsp)
    vdivpd %ymm11, %ymm8, %ymm14
    vmovupd %ymm14, OMEGA_MINUS+32(%rsp)
    vdivpd %ymm11, %ymm9, %ymm14
    vmovupd %ymm14, OMEGA_MINUS+64(%rsp)

    /* u+ = f * sum(omega+_k P_k) + (1-f)*q_i */
    vxorpd %ymm11, %ymm11, %ymm11          /* accumulator */
    /* k=1: P1 = 1/3 q_i2 - 7/6 q_i1 + 11/6 q_i */
    vbroadcastsd .LC_c1_3(%rip), %ymm14
    vmulpd %ymm2, %ymm14, %ymm14
    vbroadcastsd .LC_c7_6(%rip), %ymm15
    vmulpd %ymm3, %ymm15, %ymm15
    vsubpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_c11_6(%rip), %ymm15
    vmulpd %ymm4, %ymm15, %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vmovupd OMEGA_PLUS(%rsp), %ymm15
    vmulpd %ymm15, %ymm14, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    /* k=2: P2 = -1/6 q_i1 + 5/6 q_i + 1/3 q_ip1 */
    vbroadcastsd .LC_c1_6(%rip), %ymm14
    vmulpd %ymm3, %ymm14, %ymm14
    vbroadcastsd .LC_signbit(%rip), %ymm15
    vxorpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_c5_6(%rip), %ymm15
    vmulpd %ymm4, %ymm15, %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_c1_3(%rip), %ymm15
    vmulpd %ymm5, %ymm15, %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vmovupd OMEGA_PLUS+32(%rsp), %ymm15
    vmulpd %ymm15, %ymm14, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    /* k=3: P3 = 1/3 q_i + 5/6 q_ip1 - 1/6 q_ip2 */
    vbroadcastsd .LC_c1_3(%rip), %ymm14
    vmulpd %ymm4, %ymm14, %ymm14
    vbroadcastsd .LC_c5_6(%rip), %ymm15
    vmulpd %ymm5, %ymm15, %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    vbroadcastsd .LC_c1_6(%rip), %ymm15
    vmulpd %ymm6, %ymm15, %ymm15
    vsubpd %ymm15, %ymm14, %ymm14
    vmovupd OMEGA_PLUS+64(%rsp), %ymm15
    vmulpd %ymm15, %ymm14, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11
    /* u+ = f * acc + (1-f)*q_i */
    vmulpd %ymm0, %ymm11, %ymm11
    vmovapd %ymm4, %ymm14
    vmulpd %ymm1, %ymm14, %ymm14
    vaddpd %ymm14, %ymm11, %ymm11          /* ymm11 = u+ */

    /* u- = f * sum(omega-_k M_k) + (1-f)*q_i */
    vxorpd %ymm14, %ymm14, %ymm14          /* accumulator */
    /* k=1: M1 = -1/6 q_i2 + 5/6 q_i1 + 1/3 q_i */
    vbroadcastsd .LC_c1_6(%rip), %ymm15
    vmulpd %ymm2, %ymm15, %ymm15
    vbroadcastsd .LC_signbit(%rip), %ymm11
    vxorpd %ymm11, %ymm15, %ymm15
    vbroadcastsd .LC_c5_6(%rip), %ymm11
    vmulpd %ymm3, %ymm11, %ymm11
    vaddpd %ymm11, %ymm15, %ymm15
    vbroadcastsd .LC_c1_3(%rip), %ymm11
    vmulpd %ymm4, %ymm11, %ymm11
    vaddpd %ymm11, %ymm15, %ymm15
    vmovupd OMEGA_MINUS(%rsp), %ymm11
    vmulpd %ymm11, %ymm15, %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    /* k=2: M2 = 1/3 q_i1 + 5/6 q_i - 1/6 q_ip1 */
    vbroadcastsd .LC_c1_3(%rip), %ymm15
    vmulpd %ymm3, %ymm15, %ymm15
    vbroadcastsd .LC_c5_6(%rip), %ymm11
    vmulpd %ymm4, %ymm11, %ymm11
    vaddpd %ymm11, %ymm15, %ymm15
    vbroadcastsd .LC_c1_6(%rip), %ymm11
    vmulpd %ymm5, %ymm11, %ymm11
    vsubpd %ymm11, %ymm15, %ymm15
    vmovupd OMEGA_MINUS+32(%rsp), %ymm11
    vmulpd %ymm11, %ymm15, %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    /* k=3: M3 = 11/6 q_i - 7/6 q_ip1 + 1/3 q_ip2 */
    vbroadcastsd .LC_c11_6(%rip), %ymm15
    vmulpd %ymm4, %ymm15, %ymm15
    vbroadcastsd .LC_c7_6(%rip), %ymm11
    vmulpd %ymm5, %ymm11, %ymm11
    vsubpd %ymm11, %ymm15, %ymm15
    vbroadcastsd .LC_c1_3(%rip), %ymm11
    vmulpd %ymm6, %ymm11, %ymm11
    vaddpd %ymm11, %ymm15, %ymm15
    vmovupd OMEGA_MINUS+64(%rsp), %ymm11
    vmulpd %ymm11, %ymm15, %ymm15
    vaddpd %ymm15, %ymm14, %ymm14
    /* u- = f * acc + (1-f)*q_i */
    vmulpd %ymm0, %ymm14, %ymm14
    vmovapd %ymm4, %ymm15
    vmulpd %ymm1, %ymm15, %ymm15
    vaddpd %ymm15, %ymm14, %ymm14          /* ymm14 = u- */

    /* Flattening condition: if (u+ - q_i)*(q_i - u-) <= 0 then u+ = u- = q_i */
    vmovapd %ymm11, %ymm2                  /* save u+ in ymm2 */
    vsubpd %ymm4, %ymm11, %ymm15           /* u+ - q_i */
    vsubpd %ymm14, %ymm4, %ymm11           /* q_i - u- (ymm11 reused) */
    vmulpd %ymm11, %ymm15, %ymm15          /* product */
    vxorpd %ymm0, %ymm0, %ymm0             /* zero */
    vcmppd $0x02, %ymm15, %ymm0, %ymm0     /* mask = (product <= 0) */
    vandpd %ymm0, %ymm4, %ymm15            /* q_i where mask */
    vandnpd %ymm0, %ymm2, %ymm11           /* u+ where not mask */
    vorpd %ymm15, %ymm11, %ymm11           /* u+ result in ymm11 */
    vandpd %ymm0, %ymm4, %ymm15
    vandnpd %ymm0, %ymm14, %ymm14          /* u- where not mask */
    vorpd %ymm15, %ymm14, %ymm14           /* u- result in ymm14 */

    /* Apply floor to lane 0 (rho for group0, pressure for group1) */
    vextractf128 $0, %ymm11, %xmm15
    vmaxsd \floor_xmm, %xmm15, %xmm15
    vinsertf128 $0, %xmm15, %ymm11, %ymm11
    vextractf128 $0, %ymm14, %xmm15
    vmaxsd \floor_xmm, %xmm15, %xmm15
    vinsertf128 $0, %xmm15, %ymm14, %ymm14

    /* Store results */
    .if \store_off == 0
        vmovupd %ymm11, (\store_off)(%r13)   /* qp */
        vmovupd %ymm14, (\store_off)(%r12)   /* qm */
    .else
        /* store low 128 bits (lanes 0,1) */
        vmovupd %xmm11, (\store_off)(%r13)
        vmovupd %xmm14, (\store_off)(%r12)
        /* store lane 2 (var6) from high 128 bits */
        vextractf128 $1, %ymm11, %xmm15
        vmovsd %xmm15, (\store_off+16)(%r13)
        vextractf128 $1, %ymm14, %xmm15
        vmovsd %xmm15, (\store_off+16)(%r12)
    .endif
.endm


.section .text
.global spark_weno
.type spark_weno, @function
spark_weno:
    /* Save callee-saved registers */
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Allocate stack space for temporaries (512 bytes, 32-byte aligned) */
    subq $512, %rsp

    /* Arguments:
     * rdi = n, rsi = q, rdx = flat, xmm0 = smalldens, xmm1 = smallpres,
     * r8 = qm, r9 = qp
     */
    movq %rdi, %rcx            /* loop counter n */
    testq %rcx, %rcx
    jle .Lend

    /* Broadcast smalldens and smallpres to YMM12, YMM13 */
    vbroadcastsd %xmm0, %ymm12
    vbroadcastsd %xmm1, %ymm13

    /* Set up pointers:
     * r11 = base_q (points to cell i-2, initially q)
     * r12 = qm_ptr
     * r13 = qp_ptr
     * r14 = flat_ptr
     */
    movq %rsi, %r11
    movq %r8, %r12
    movq %r9, %r13
    movq %rdx, %r14

.Lloop_cell:
    /* Load flat[i] and broadcast to ymm0 (f), compute 1-f in ymm1 */
    vmovsd (%r14), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovapd .LC_one(%rip), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1

    /* Group 0: variables 0-3 (rho, u, v, w) */
    DO_GROUP 0, 0, %xmm12

    /* Group 1: variables 4-6 (p, gamma, internal energy) */
    DO_GROUP 32, 32, %xmm13

    /* Advance pointers to next cell */
    addq $56, %r11      /* 7 doubles * 8 bytes = 56 */
    addq $56, %r12
    addq $56, %r13
    addq $8, %r14
    decq %rcx
    jnz .Lloop_cell

.Lend:
    addq $512, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size spark_weno, .-spark_weno
