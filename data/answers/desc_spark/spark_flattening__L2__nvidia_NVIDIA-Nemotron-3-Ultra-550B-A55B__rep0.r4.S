.section .rodata
.align 32
const_eta:     .double 1e-99
const_zero:    .double 0.0
const_one:     .double 1.0
const_8p5:     .double 8.5
const_10:      .double 10.0
const_1p5:     .double 1.5
const_2:       .double 2.0
abs_mask:      .quad 0x7fffffffffffffff

.text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    // Prologue: save callee-saved XMM registers (XMM6-XMM15) on stack
    pushq    %rbp
    movq     %rsp, %rbp
    subq     $160, %rsp            // 10 registers * 16 bytes
    vmovdqa  %xmm6,  0(%rsp)
    vmovdqa  %xmm7, 16(%rsp)
    vmovdqa  %xmm8, 32(%rsp)
    vmovdqa  %xmm9, 48(%rsp)
    vmovdqa  %xmm10, 64(%rsp)
    vmovdqa  %xmm11, 80(%rsp)
    vmovdqa  %xmm12, 96(%rsp)
    vmovdqa  %xmm13, 112(%rsp)
    vmovdqa  %xmm14, 128(%rsp)
    vmovdqa  %xmm15, 144(%rsp)

    // Load constants into XMM8-XMM15
    vmovsd   const_eta(%rip),   %xmm8    // eta
    vmovsd   const_zero(%rip),  %xmm9    // 0.0
    vmovsd   const_one(%rip),   %xmm10   // 1.0
    vmovsd   const_8p5(%rip),   %xmm11   // 8.5
    vmovsd   const_10(%rip),    %xmm12   // 10.0
    vmovsd   const_1p5(%rip),   %xmm13   // 1.5
    vmovsd   const_2(%rip),     %xmm14   // 2.0
    vmovq    abs_mask(%rip),    %xmm15   // absolute value mask

    // Arguments: rdi = n, rsi = q, rdx = flat
    // Base pointer for cell j: q + 56*(j+3)
    // For j = -1: base = q + 56*2 = q + 112
    leaq     112(%rsi), %r10

    // We'll compute f_j for j = -1, 0, 1 into xmm0, xmm1, xmm2 (sliding window)
    // xmm3 will be used as temporary for computation

    // ---- Compute f for j = -1 ----
    call     compute_f           // result in xmm3
    vmovapd  %xmm3, %xmm0        // f_{-1}
    addq     $56, %r10           // advance to j = 0

    // ---- Compute f for j = 0 ----
    call     compute_f
    vmovapd  %xmm3, %xmm1        // f_0
    addq     $56, %r10           // advance to j = 1

    // ---- Compute f for j = 1 ----
    call     compute_f
    vmovapd  %xmm3, %xmm2        // f_1
    addq     $56, %r10           // advance to j = 2

    // flat[0] = min(f_{-1}, f_0, f_1)
    vminpd   %xmm1, %xmm0, %xmm3 // min(f_0, f_1)
    vminpd   %xmm0, %xmm3, %xmm3 // min(f_{-1}, ...)
    vmovsd   %xmm3, (%rdx)       // store flat[0]

    // If n == 1, we are done
    cmpq     $1, %rdi
    je       done

    // Loop for i = 1 to n-1
    // At this point: xmm0 = f_{i-2}, xmm1 = f_{i-1}, xmm2 = f_i, r10 points to cell j = i+1
    movq     $1, %rcx            // i = 1
loop_i:
    // Compute f_{i+1} (current r10 points to j = i+1)
    call     compute_f           // result in xmm3

    // flat[i] = min(f_{i-1}, f_i, f_{i+1}) = min(xmm1, xmm2, xmm3)
    vminpd   %xmm2, %xmm3, %xmm4 // min(f_i, f_{i+1})
    vminpd   %xmm1, %xmm4, %xmm4 // min(f_{i-1}, ...)
    vmovsd   %xmm4, (%rdx, %rcx, 8)  // store flat[i]

    // Shift sliding window: f_{i-2}=f_{i-1}, f_{i-1}=f_i, f_i=f_{i+1}
    vmovapd  %xmm1, %xmm0
    vmovapd  %xmm2, %xmm1
    vmovapd  %xmm3, %xmm2

    // Advance base pointer to next cell
    addq     $56, %r10

    // Increment i and loop
    incq     %rcx
    cmpq     %rdi, %rcx
    jl       loop_i

done:
    // Restore callee-saved XMM registers
    vmovdqa  0(%rsp),  %xmm6
    vmovdqa  16(%rsp), %xmm7
    vmovdqa  32(%rsp), %xmm8
    vmovdqa  48(%rsp), %xmm9
    vmovdqa  64(%rsp), %xmm10
    vmovdqa  80(%rsp), %xmm11
    vmovdqa  96(%rsp), %xmm12
    vmovdqa  112(%rsp), %xmm13
    vmovdqa  128(%rsp), %xmm14
    vmovdqa  144(%rsp), %xmm15
    addq     $160, %rsp
    vzeroupper
    leave
    ret

// compute_f: computes f_j for cell j whose base address is in %r10
// Uses constants in xmm8-xmm15
// Returns result in xmm3
// Clobbers: xmm3, xmm4, xmm5, xmm6 (and condition flags)
compute_f:
    // Load pressures
    // p_jm2 = base - 80
    // p_jm1 = base - 24
    // p_j   = base + 32
    // p_jp1 = base + 88
    // p_jp2 = base + 144
    // u_jm1 = base - 48
    // u_jp1 = base + 64
    // gamma_j = base + 40

    // Delta_p = |p_jp1 - p_jm1|
    vmovsd   88(%r10), %xmm3          // p_jp1
    vsubsd   -24(%r10), %xmm3, %xmm3  // p_jp1 - p_jm1
    vandpd   %xmm15, %xmm3, %xmm3     // |Delta_p|

    // denom_b = max(eta, |p_jp2 - p_jm2|)
    vmovsd   144(%r10), %xmm4         // p_jp2
    vsubsd   -80(%r10), %xmm4, %xmm4  // p_jp2 - p_jm2
    vandpd   %xmm15, %xmm4, %xmm4     // |...|
    vmaxsd   %xmm8, %xmm4, %xmm4      // max(eta, ...) = denom_b

    // b = Delta_p / denom_b
    vdivsd   %xmm4, %xmm3, %xmm5      // xmm5 = b

    // Z = Delta_p / (gamma_j * p_j)
    vmovsd   40(%r10), %xmm4          // gamma_j
    vmovsd   32(%r10), %xmm6          // p_j
    vmulsd   %xmm6, %xmm4, %xmm4      // gamma_j * p_j
    vdivsd   %xmm4, %xmm3, %xmm4      // xmm4 = Z

    // a = max(0, min(1, 8.5 - 10*b))
    vmulsd   %xmm12, %xmm5, %xmm5     // 10*b
    vsubsd   %xmm5, %xmm11, %xmm5     // 8.5 - 10*b
    vmaxsd   %xmm9, %xmm5, %xmm5      // max(0, ...)
    vminsd   %xmm10, %xmm5, %xmm5     // min(1, ...) -> a in xmm5

    // tmp = max(0, min(1, 1.5 - 2*Z))
    vmulsd   %xmm14, %xmm4, %xmm4     // 2*Z
    vsubsd   %xmm4, %xmm13, %xmm4     // 1.5 - 2*Z
    vmaxsd   %xmm9, %xmm4, %xmm4      // max(0, ...)
    vminsd   %xmm10, %xmm4, %xmm4     // min(1, ...) -> tmp in xmm4

    // f_cond = max(a, tmp)
    vmaxsd   %xmm4, %xmm5, %xmm5      // xmm5 = f_cond

    // Condition: u_jp1 < u_jm1
    vmovsd   64(%r10), %xmm4          // u_jp1
    vmovsd   -48(%r10), %xmm6         // u_jm1
    vcomisd  %xmm6, %xmm4             // compare u_jp1 and u_jm1 (xmm4 - xmm6)
    jb       cond_true                // if u_jp1 < u_jm1
    // else f = 1
    vmovapd  %xmm10, %xmm3            // xmm3 = 1.0
    ret
cond_true:
    vmovapd  %xmm5, %xmm3             // xmm3 = f_cond
    ret

.size spark_flattening, .-spark_flattening
