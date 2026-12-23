/* ni_flattening.S - AVX2 implementation */
.section .rodata
.align 32
inc_vec:      .quad 0, 7, 14, 21          /* element strides (7 doubles per cell) */
all_ones:     .quad -1, -1, -1, -1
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
    /* Load constants into YMM registers */
    vmovdqa inc_vec(%rip), %ymm9
    vmovdqa all_ones(%rip), %ymm10
    vmovdqa abs_mask(%rip), %ymm11
    vmovapd c_0p85(%rip), %ymm12
    vmovapd c_0p10(%rip), %ymm13
    vmovapd c_0p75(%rip), %ymm14
    vmovapd c_0p50(%rip), %ymm15

    /* Arguments: rdi = n, rsi = q, rdx = flat */
    mov %rdi, %rcx           /* rcx = n */
    shr $2, %rcx             /* rcx = n/4 (vector iterations) */
    test %rcx, %rcx
    jz 1f                    /* jump to scalar if n < 4 */

    /* Initialize base element indices for cell 0:
       cell i starts at 7*(i+2) = 7i+14.
       pressure at offset 4 -> 7i+18
       x-velocity at offset 1 -> 7i+15
       gamma at offset 5 -> 7i+19
    */
    mov $18, %r9            /* base_p_idx = 7*0 + 18 */
    mov $15, %r10           /* base_x_idx = 7*0 + 15 */
    mov $19, %r11           /* base_g_idx = 7*0 + 19 */
    xor %r8, %r8            /* r8 = cell index i (0,4,8,...) */

.align 16
2:  /* Vector loop (process 4 cells per iteration) */
    /* --- Pressure gathers (mask in %ymm1, results in %ymm2..%ymm6) --- */
    /* p_m2: indices = base_p_idx - 14 */
    vmovapd %ymm10, %ymm1
    mov %r9, %rax
    sub $14, %rax
    vpbroadcastq %rax, %ymm0
    vpaddq %ymm9, %ymm0, %ymm0
    vgatherqpd (%rsi, %ymm0, 8), %ymm1, %ymm2

    /* p_m1: indices = base_p_idx - 7 */
    vmovapd %ymm10, %ymm1
    mov %r9, %rax
    sub $7, %rax
    vpbroadcastq %rax, %ymm0
    vpaddq %ymm9, %ymm0, %ymm0
    vgatherqpd (%rsi, %ymm0, 8), %ymm1, %ymm3

    /* p: indices = base_p_idx */
    vmovapd %ymm10, %ymm1
    vpbroadcastq %r9, %ymm0
    vpaddq %ymm9, %ymm0, %ymm0
    vgatherqpd (%rsi, %ymm0, 8), %ymm1, %ymm4

    /* p_p1: indices = base_p_idx + 7 */
    vmovapd %ymm10, %ymm1
    mov %r9, %rax
    add $7, %rax
    vpbroadcastq %rax, %ymm0
    vpaddq %ymm9, %ymm0, %ymm0
    vgatherqpd (%rsi, %ymm0, 8), %ymm1, %ymm5

    /* p_p2: indices = base_p_idx + 14 */
    vmovapd %ymm10, %ymm1
    mov %r9, %rax
    add $14, %rax
    vpbroadcastq %rax, %ymm0
    vpaddq %ymm9, %ymm0, %ymm0
    vgatherqpd (%rsi, %ymm0, 8), %ymm1, %ymm6

    /* --- X-velocity gathers --- */
    /* xvel_i: indices = base_x_idx */
    vmovapd %ymm10, %ymm1
    vpbroadcastq %r10, %ymm0
    vpaddq %ymm9, %ymm0, %ymm0
    vgatherqpd (%rsi, %ymm0, 8), %ymm1, %ymm7

    /* xvel_i+1: indices = base_x_idx + 7 */
    vmovapd %ymm10, %ymm1
    mov %r10, %rax
    add $7, %rax
    vpbroadcastq %rax, %ymm0
    vpaddq %ymm9, %ymm0, %ymm0
    vgatherqpd (%rsi, %ymm0, 8), %ymm1, %ymm8

    /* --- Gamma gather (into %ymm0, free after gathers) --- */
    vmovapd %ymm10, %ymm1
    vpbroadcastq %r11, %ymm0
    vpaddq %ymm9, %ymm0, %ymm0
    vgatherqpd (%rsi, %ymm0, 8), %ymm1, %ymm0

    /* --- Compute d = |p_p1 - p_m1| (result in %ymm3) --- */
    vsubpd %ymm3, %ymm5, %ymm3    /* p_p1 - p_m1 */
    vandpd %ymm11, %ymm3, %ymm3   /* d */

    /* --- Compute denom_b = |p_p2 - p_m2| (result in %ymm1) --- */
    vsubpd %ymm2, %ymm6, %ymm1    /* p_p2 - p_m2 */
    vandpd %ymm11, %ymm1, %ymm1   /* denom_b */

    /* --- b = d / max(denom_b, 1e-99) (result in %ymm1) --- */
    vmaxpd c_1e99(%rip), %ymm1, %ymm1
    vdivpd %ymm1, %ymm3, %ymm1    /* ymm1 = b */

    /* --- z = d / (gamma * p) (result in %ymm0) --- */
    vmulpd %ymm4, %ymm0, %ymm2    /* gamma * p (ymm2 free) */
    vdivpd %ymm2, %ymm3, %ymm0    /* ymm0 = z */

    /* --- t1 = clamp((0.85 - b)/0.10, 0, 1) (result in %ymm2) --- */
    vsubpd %ymm1, %ymm12, %ymm2   /* 0.85 - b */
    vdivpd %ymm13, %ymm2, %ymm2   /* /0.10 */
    vmaxpd c_zero(%rip), %ymm2, %ymm2
    vminpd c_one(%rip), %ymm2, %ymm2

    /* --- t2 = min((0.75 - z)/0.50, 1) (result in %ymm3) --- */
    vsubpd %ymm0, %ymm14, %ymm3   /* 0.75 - z */
    vdivpd %ymm15, %ymm3, %ymm3   /* /0.50 */
    vminpd c_one(%rip), %ymm3, %ymm3

    /* --- flat_val = max(t1, t2) (result in %ymm3) --- */
    vmaxpd %ymm2, %ymm3, %ymm3

    /* --- Conditional blend: if xvel_i+1 < xvel_i use computed, else 1.0 --- */
    vcmppd $1, %ymm8, %ymm7, %ymm0   /* mask = (xvel_i+1 < xvel_i) in %ymm0 */
    vblendvpd %ymm3, c_one(%rip), %ymm3   /* blend(1.0, computed, mask) -> %ymm3 */

    /* --- Store results --- */
    vmovupd %ymm3, (%rdx, %r8, 8)

    /* --- Advance pointers --- */
    add $4, %r8
    add $28, %r9       /* 4 cells * 7 elements = 28 */
    add $28, %r10
    add $28, %r11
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
