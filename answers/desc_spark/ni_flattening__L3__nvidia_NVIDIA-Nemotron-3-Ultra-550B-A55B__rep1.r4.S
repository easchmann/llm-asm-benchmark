/* ni_flattening.S - AVX2 implementation */
.section .rodata
.align 32
init_inc:     .quad 0, 7, 14, 21          /* initial index increments for 4 cells */
loop_inc:     .quad 28, 28, 28, 28        /* per-iteration index increment (4 cells * 7) */
offset_14:    .quad 14, 14, 14, 14        /* constant 14 */
offset_7:     .quad 7, 7, 7, 7            /* constant 7 */
offset_3:     .quad 3, 3, 3, 3            /* constant 3 */
offset_1:     .quad 1, 1, 1, 1            /* constant 1 */
all_ones:     .quad -1, -1, -1, -1        /* all bits set for gather mask */
abs_mask:     .quad 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff, 0x7fffffffffffffff
c_0p85:       .double 0.85, 0.85, 0.85, 0.85
c_0p10:       .double 0.10, 0.10, 0.10, 0.10
c_0p75:       .double 0.75, 0.75, 0.75, 0.75
c_0p50:       .double 0.50, 0.50, 0.50, 0.50
c_one:        .double 1.0, 1.0, 1.0, 1.0
c_zero:       .double 0.0, 0.0, 0.0, 0.0
c_1e99:       .double 1e-99, 1e-99, 1e-99, 1e-99

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    /* Arguments: rdi = n, rsi = q, rdx = flat */
    mov %rdi, %rcx           /* rcx = n */
    shr $2, %rcx             /* rcx = n/4 (vector iterations) */
    test %rcx, %rcx
    jz 1f                    /* jump to scalar if n < 4 */

    /* Initialize base_p indices for cell 0:
       pressure index = 7*(i+2)+4 = 7i+18.
       For i=0,1,2,3: 18, 25, 32, 39 = 18 + (0,7,14,21)
    */
    mov $18, %rax
    vmovq %rax, %xmm0
    vpbroadcastq %xmm0, %ymm1          /* %ymm1 = base_p (broadcast 18) */
    vpaddq init_inc(%rip), %ymm1, %ymm1 /* %ymm1 = 18,25,32,39 */
    xor %r8, %r8                       /* r8 = flat index (0,4,8,...) */

.align 16
2:  /* Vector loop (process 4 cells per iteration) */
    /* Compute base_x = base_p - 3 (xvel offset 1 vs pressure offset 4) */
    vmovapd %ymm1, %ymm2
    vpsubq offset_3(%rip), %ymm2, %ymm2   /* %ymm2 = base_x */

    /* Compute base_g = base_p + 1 (gamma offset 5 vs pressure offset 4) */
    vmovapd %ymm1, %ymm3
    vpaddq offset_1(%rip), %ymm3, %ymm3   /* %ymm3 = base_g */

    /* --- Pressure gathers (results in %ymm5..%ymm9) --- */
    /* p_m2: base_p - 14 */
    vmovapd %ymm1, %ymm4
    vpsubq offset_14(%rip), %ymm4, %ymm4
    vmovapd all_ones(%rip), %ymm0
    vgatherqpd (%rsi, %ymm4, 8), %ymm0, %ymm5

    /* p_m1: base_p - 7 */
    vmovapd %ymm1, %ymm4
    vpsubq offset_7(%rip), %ymm4, %ymm4
    vmovapd all_ones(%rip), %ymm0
    vgatherqpd (%rsi, %ymm4, 8), %ymm0, %ymm6

    /* p: base_p */
    vmovapd %ymm1, %ymm4
    vmovapd all_ones(%rip), %ymm0
    vgatherqpd (%rsi, %ymm4, 8), %ymm0, %ymm7

    /* p_p1: base_p + 7 */
    vmovapd %ymm1, %ymm4
    vpaddq offset_7(%rip), %ymm4, %ymm4
    vmovapd all_ones(%rip), %ymm0
    vgatherqpd (%rsi, %ymm4, 8), %ymm0, %ymm8

    /* p_p2: base_p + 14 */
    vmovapd %ymm1, %ymm4
    vpaddq offset_14(%rip), %ymm4, %ymm4
    vmovapd all_ones(%rip), %ymm0
    vgatherqpd (%rsi, %ymm4, 8), %ymm0, %ymm9

    /* --- X-velocity gathers --- */
    /* xvel_i: base_x */
    vmovapd %ymm2, %ymm4
    vmovapd all_ones(%rip), %ymm0
    vgatherqpd (%rsi, %ymm4, 8), %ymm0, %ymm10

    /* xvel_i+1: base_x + 7 */
    vmovapd %ymm2, %ymm4
    vpaddq offset_7(%rip), %ymm4, %ymm4
    vmovapd all_ones(%rip), %ymm0
    vgatherqpd (%rsi, %ymm4, 8), %ymm0, %ymm11

    /* --- Gamma gather --- */
    vmovapd %ymm3, %ymm4
    vmovapd all_ones(%rip), %ymm0
    vgatherqpd (%rsi, %ymm4, 8), %ymm0, %ymm12

    /* --- Compute d = |p_p1 - p_m1| (result in %ymm13) --- */
    vsubpd %ymm6, %ymm8, %ymm13       /* p_p1 - p_m1 */
    vandpd abs_mask(%rip), %ymm13, %ymm13  /* d */

    /* --- Compute denom_b = |p_p2 - p_m2| (result in %ymm14) --- */
    vsubpd %ymm5, %ymm9, %ymm14       /* p_p2 - p_m2 */
    vandpd abs_mask(%rip), %ymm14, %ymm14  /* denom_b */

    /* --- b = d / max(denom_b, 1e-99) (result in %ymm14) --- */
    vmaxpd c_1e99(%rip), %ymm14, %ymm14
    vdivpd %ymm14, %ymm13, %ymm14     /* %ymm14 = b */

    /* --- z = d / (gamma * p) (result in %ymm15) --- */
    vmulpd %ymm7, %ymm12, %ymm15      /* gamma * p */
    vdivpd %ymm15, %ymm13, %ymm15     /* %ymm15 = z */

    /* --- t1 = clamp((0.85 - b)/0.10, 0, 1) (result in %ymm13) --- */
    vsubpd %ymm14, c_0p85(%rip), %ymm13  /* 0.85 - b */
    vdivpd c_0p10(%rip), %ymm13, %ymm13  /* /0.10 */
    vmaxpd c_zero(%rip), %ymm13, %ymm13
    vminpd c_one(%rip), %ymm13, %ymm13

    /* --- t2 = min((0.75 - z)/0.50, 1) (result in %ymm14) --- */
    vsubpd %ymm15, c_0p75(%rip), %ymm14  /* 0.75 - z */
    vdivpd c_0p50(%rip), %ymm14, %ymm14  /* /0.50 */
    vminpd c_one(%rip), %ymm14, %ymm14

    /* --- flat_val = max(t1, t2) (result in %ymm14) --- */
    vmaxpd %ymm13, %ymm14, %ymm14

    /* --- Conditional blend: if xvel_i+1 < xvel_i use computed, else 1.0 --- */
    /* mask = (xvel_i+1 < xvel_i) -> %ymm4 */
    vcmppd $1, %ymm11, %ymm10, %ymm4   /* LT: xvel_ip1 < xvel_i */
    /* Move mask to %ymm0 for vblendvpd (implicit mask) */
    vmovapd %ymm4, %ymm0
    vmovapd c_one(%rip), %ymm15        /* 1.0 in %ymm15 */
    vblendvpd %ymm15, %ymm14, %ymm14   /* blend(1.0, computed, mask) -> %ymm14 */

    /* --- Store results --- */
    vmovupd %ymm14, (%rdx, %r8, 8)

    /* --- Advance pointers --- */
    add $4, %r8
    vpaddq loop_inc(%rip), %ymm1, %ymm1  /* base_p += 28 */
    dec %rcx
    jnz 2b

1:  /* Scalar loop for remaining cells */
    cmp %r8, %rdi
    jge 3f

    /* Compute base address of cell i: q + 56*i + 112 (byte offset) */
    mov %r8, %rax
    imul $56, %rax
    add %rsi, %rax
    add $112, %rax

    /* Load required values */
    movsd 32(%rax), %xmm0      /* pressure_i */
    movsd 40(%rax), %xmm1      /* gamma_i */
    movsd 8(%rax), %xmm2       /* xvel_i */
    movsd -80(%rax), %xmm3     /* pressure_i-2 */
    movsd -24(%rax), %xmm4     /* pressure_i-1 */
    movsd 88(%rax), %xmm5      /* pressure_i+1 */
    movsd 144(%rax), %xmm6     /* pressure_i+2 */
    movsd 64(%rax), %xmm7      /* xvel_i+1 */

    /* d = |p_i+1 - p_i-1| */
    subsd %xmm4, %xmm5
    andpd abs_mask(%rip), %xmm5

    /* denom_b = |p_i+2 - p_i-2| */
    subsd %xmm3, %xmm6
    andpd abs_mask(%rip), %xmm6

    /* b = d / max(denom_b, 1e-99) */
    movsd %xmm5, %xmm3         /* save d in xmm3 */
    maxsd c_1e99(%rip), %xmm6
    divsd %xmm6, %xmm5         /* xmm5 = b */

    /* z = d / (gamma * p) */
    mulsd %xmm0, %xmm1         /* gamma * p */
    divsd %xmm1, %xmm3         /* xmm3 = z */

    /* t1 = clamp((0.85 - b)/0.10, 0, 1) */
    movsd c_0p85(%rip), %xmm0
    subsd %xmm5, %xmm0
    divsd c_0p10(%rip), %xmm0
    maxsd c_zero(%rip), %xmm0
    minsd c_one(%rip), %xmm0

    /* t2 = min((0.75 - z)/0.50, 1) */
    movsd c_0p75(%rip), %xmm1
    subsd %xmm3, %xmm1
    divsd c_0p50(%rip), %xmm1
    minsd c_one(%rip), %xmm1

    /* flat_val = max(t1, t2) */
    maxsd %xmm1, %xmm0

    /* Condition: if xvel_i+1 < xvel_i use computed, else 1.0 */
    ucomisd %xmm7, %xmm2       /* compare xvel_i+1 (xmm7) and xvel_i (xmm2) */
    jb 2f                      /* jump if xvel_i+1 < xvel_i (CF=1) */
    movsd c_one(%rip), %xmm0
2:
    movsd %xmm0, (%rdx, %r8, 8)

    inc %r8
    jmp 1b

3:  /* Done */
    ret
.size ni_flattening, .-ni_flattening
