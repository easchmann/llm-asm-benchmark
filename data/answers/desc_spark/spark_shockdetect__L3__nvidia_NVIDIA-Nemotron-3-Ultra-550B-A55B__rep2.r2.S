.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
const_minus_0_2:
    .double -0.2

.section .text
.align 16
.globl spark_shockdetect
.type spark_shockdetect, @function
spark_shockdetect:
    .cfi_startproc
    /*
     * System V AMD64 calling convention:
     *   %rdi = n (long)
     *   %rsi = q (const double *)
     *   %xmm0 = tiny (double)
     *   %rdx = shock (long *)
     */
    movq    %rsi, %r8                // %r8 = pointer to cell i-1 (starts at q, cell -1)
    leaq    56(%rsi), %r9            // %r9 = pointer to cell i   (starts at q+56, cell 0)
    leaq    112(%rsi), %r10          // %r10 = pointer to cell i+1 (starts at q+112, cell 1)
    xorq    %rcx, %rcx               // %rcx = loop index i = 0
    movsd   %xmm0, %xmm7             // %xmm7 = tiny (preserve across loop)
    movsd   const_minus_0_2(%rip), %xmm8   // %xmm8 = -0.2
    movq    abs_mask(%rip), %xmm9    // %xmm9 = absolute value mask (low 64 bits, high 64 bits zero)

.Loop:
    cmpq    %rdi, %rcx
    jge     .Done

    /* Load pressures: p_im1, p_i, p_ip1 (offset 4*8 = 32) */
    movsd   32(%r8), %xmm1           // p_{i-1}
    movsd   32(%r9), %xmm2           // p_i
    movsd   32(%r10), %xmm3          // p_{i+1}

    /* abs_diff = |p_{i+1} - p_{i-1}| */
    movsd   %xmm3, %xmm4
    subsd   %xmm1, %xmm4
    andpd   %xmm9, %xmm4             // absolute value (low 64 bits)

    /* min_p = min(p_{i-1}, p_i, p_{i+1}) */
    movsd   %xmm1, %xmm5
    minsd   %xmm2, %xmm5
    minsd   %xmm3, %xmm5

    /* Condition 1: abs_diff >= min_p */
    ucomisd %xmm5, %xmm4
    setae   %al                      // %al = 1 if abs_diff >= min_p

    /* Load x-velocities: u_{i-1}, u_{i+1} (offset 1*8 = 8) */
    movsd   8(%r8), %xmm10           // u_{i-1}
    movsd   8(%r10), %xmm11          // u_{i+1}
    /* u_diff = u_{i+1} - u_{i-1} */
    movsd   %xmm11, %xmm12
    subsd   %xmm10, %xmm12           // %xmm12 = u_diff

    /* Compute sound speeds c = sqrt(gamma * p / max(density, tiny)) for three cells */
    /* Cell i-1 */
    movsd   0(%r8), %xmm13           // density_{i-1}
    maxsd   %xmm7, %xmm13            // max(density, tiny)
    movsd   40(%r8), %xmm14          // gamma_{i-1} (offset 5*8 = 40)
    mulsd   %xmm1, %xmm14            // gamma * p_{i-1}
    divsd   %xmm13, %xmm14
    sqrtsd  %xmm14, %xmm14           // %xmm14 = c_{i-1}

    /* Cell i */
    movsd   0(%r9), %xmm13           // density_i
    maxsd   %xmm7, %xmm13
    movsd   40(%r9), %xmm15          // gamma_i
    mulsd   %xmm2, %xmm15            // gamma * p_i
    divsd   %xmm13, %xmm15
    sqrtsd  %xmm15, %xmm15           // %xmm15 = c_i

    /* Cell i+1 */
    movsd   0(%r10), %xmm13          // density_{i+1}
    maxsd   %xmm7, %xmm13
    movsd   40(%r10), %xmm0          // gamma_{i+1} (reuse %xmm0)
    mulsd   %xmm3, %xmm0             // gamma * p_{i+1}
    divsd   %xmm13, %xmm0
    sqrtsd  %xmm0, %xmm0             // %xmm0 = c_{i+1}

    /* min_c = min(c_{i-1}, c_i, c_{i+1}) */
    movsd   %xmm14, %xmm13
    minsd   %xmm15, %xmm13
    minsd   %xmm0, %xmm13            // %xmm13 = min_c

    /* threshold = -0.2 * min_c */
    mulsd   %xmm8, %xmm13            // %xmm13 = -0.2 * min_c

    /* Condition 2: u_diff <= threshold */
    ucomisd %xmm13, %xmm12
    setbe   %cl                      // %cl = 1 if u_diff <= threshold

    /* Combine conditions */
    andb    %cl, %al                 // %al = 1 if both conditions true
    movzbl  %al, %eax                // zero-extend to 64-bit (0 or 1)
    movq    %rax, (%rdx, %rcx, 8)    // shock[i] = rax

    /* Advance to next cell */
    addq    $56, %r8                 // each cell = 7 doubles = 56 bytes
    addq    $56, %r9
    addq    $56, %r10
    incq    %rcx
    jmp     .Loop

.Done:
    ret
    .cfi_endproc
.size spark_shockdetect, .-spark_shockdetect
