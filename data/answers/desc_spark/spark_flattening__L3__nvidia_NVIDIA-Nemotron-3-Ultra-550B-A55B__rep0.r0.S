.section .rodata
.align 16
c_0p85:     .double 0.85
c_0p75:     .double 0.75
c_0p25:     .double 0.25
c_10:       .double 10.0
c_2:        .double 2.0
c_1:        .double 1.0
c_1e_99:    .double 1e-99
abs_mask:   .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF

.section .text
.globl spark_flattening
.type spark_flattening, @function

.macro COMPUTE_VAL base, off_p_jm2, off_p_jm1, off_p_j, off_p_jp1, off_p_jp2, off_vx_jm1, off_vx_jp1, off_gamma_j
    // Load the 8 needed values from the structure array
    movsd \off_p_jm2(\base), %xmm0      // p_{j-2}
    movsd \off_p_jm1(\base), %xmm1      // p_{j-1}
    movsd \off_p_j(\base),   %xmm2      // p_j
    movsd \off_p_jp1(\base), %xmm3      // p_{j+1}
    movsd \off_p_jp2(\base), %xmm4      // p_{j+2}
    movsd \off_vx_jm1(\base), %xmm5     // vx_{j-1}
    movsd \off_vx_jp1(\base), %xmm6     // vx_{j+1}
    movsd \off_gamma_j(\base), %xmm7    // gamma_j

    // d = |p_{j+1} - p_{j-1}|
    movsd %xmm3, %xmm9
    subsd %xmm1, %xmm9
    andpd abs_mask(%rip), %xmm9

    // denom = |p_{j+2} - p_{j-2}|
    movsd %xmm4, %xmm1
    subsd %xmm0, %xmm1
    andpd abs_mask(%rip), %xmm1

    // denom = max(denom, 1e-99)
    movsd c_1e_99(%rip), %xmm0
    maxsd %xmm0, %xmm1

    // beta = d / denom
    movsd %xmm9, %xmm3          // save d in xmm3
    divsd %xmm1, %xmm9          // xmm9 = beta

    // gamma * p_j
    movsd %xmm7, %xmm0
    mulsd %xmm2, %xmm0          // xmm0 = gamma_j * p_j

    // z = d / (gamma_j * p_j)
    divsd %xmm0, %xmm3          // xmm3 = z

    // term1 = (0.85 - beta) * 10, clamped to [0,1]
    movsd %xmm10, %xmm1         // 0.85
    subsd %xmm9, %xmm1
    mulsd %xmm13, %xmm1         // *10
    xorpd %xmm0, %xmm0          // 0.0
    maxsd %xmm0, %xmm1
    minsd %xmm15, %xmm1         // min with 1.0

    // term2 = (0.75 - z) * 2, capped at 1
    movsd %xmm11, %xmm0         // 0.75
    subsd %xmm3, %xmm0
    mulsd %xmm14, %xmm0         // *2
    minsd %xmm15, %xmm0

    // val = max(term1, term2)
    maxsd %xmm0, %xmm1          // val in xmm1

    // if (vx_{j+1} < vx_{j-1}) keep val else val = 1.0
    ucomisd %xmm6, %xmm5        // compare vx_{j+1} and vx_{j-1}
    jae .Lelse_\@
    jmp .Lendif_\@
.Lelse_\@:
    movsd %xmm15, %xmm1         // val = 1.0
.Lendif_\@:

    // min_val = min(min_val, val)
    minsd %xmm1, %xmm8
.endm

spark_flattening:
    // Load constants into XMM registers (caller-saved, so free to use)
    movsd c_0p85(%rip),  %xmm10
    movsd c_0p75(%rip),  %xmm11
    movsd c_0p25(%rip),  %xmm12
    movsd c_10(%rip),    %xmm13
    movsd c_2(%rip),     %xmm14
    movsd c_1(%rip),     %xmm15

    mov    %rsi, %rax             // base = q
    xor    %rcx, %rcx             // i = 0

.loop:
    cmp    %rdi, %rcx
    jge    .done

    movsd  %xmm15, %xmm8          // min_val = 1.0

    // j = i-1
    COMPUTE_VAL %rax, 32, 88, 144, 200, 256, 64, 176, 152
    // j = i
    COMPUTE_VAL %rax, 88, 144, 200, 256, 312, 176, 232, 208
    // j = i+1
    COMPUTE_VAL %rax, 144, 200, 256, 312, 368, 232, 288, 264

    movsd  %xmm8, (%rdx,%rcx,8)   // flat[i] = min_val

    add    $56, %rax              // advance base by one cell (7 doubles * 8 bytes)
    inc    %rcx
    jmp    .loop

.done:
    ret
.size spark_flattening, .-spark_flattening
