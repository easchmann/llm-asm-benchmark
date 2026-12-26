.section .rodata
.align 32
// Double constants
const_eta:     .double 1e-99
const_0:       .double 0.0
const_1:       .double 1.0
const_8p5:     .double 8.5
const_10:      .double 10.0
const_1p5:     .double 1.5
const_2:       .double 2.0
const_085:     .double 0.85
const_075:     .double 0.75
const_025:     .double 0.25
const_01:      .double 0.1
const_05:      .double 0.5
abs_mask:      .quad 0x7fffffffffffffff

.text
.globl spark_flattening
.type spark_flattening, @function

spark_flattening:
    // Prologue
    pushq    %rbp
    movq     %rsp, %rbp

    // Load constants into XMM registers
    vmovsd   const_eta(%rip), %xmm8      // eta
    vmovsd   const_0(%rip), %xmm9        // 0.0
    vmovsd   const_1(%rip), %xmm10       // 1.0
    vmovsd   const_8p5(%rip), %xmm11     // 8.5
    vmovsd   const_10(%rip), %xmm12      // 10.0
    vmovsd   const_1p5(%rip), %xmm13     // 1.5
    vmovsd   const_2(%rip), %xmm14       // 2.0
    vmovsd   abs_mask(%rip), %xmm15      // abs mask

    // rdi = n, rsi = q, rdx = flat
    // Initialize base pointer for j = -1: base = q + 56*( -1 + 3 ) = q + 112
    leaq     112(%rsi), %r10             // %r10 = base_j for j = -1

    // We'll compute f for j = -1, 0, 1 first
    // Registers for sliding window: f_jm2, f_jm1, f_j
    // Use xmm0, xmm1, xmm2

    // ---- Compute f for j = -1 ----
    call     compute_f                   // result in xmm0
    vmovapd  %xmm0, %xmm0                // f_jm2 = f_{-1}

    // Increment base for j = 0
    addq     $56, %r10

    // ---- Compute f for j = 0 ----
    call     compute_f                   // result in xmm0
    vmovapd  %xmm0, %xmm1                // f_jm1 = f_0

    // Increment base for j = 1
    addq     $56, %r10

    // ---- Compute f for j = 1 ----
    call     compute_f                   // result in xmm0
    vmovapd  %xmm0, %xmm2                // f_j = f_1

    // flat[0] = min(f_{-1}, f_0, f_1)
    vminpd   %xmm1, %xmm0, %xmm3         // min(f_0, f_1)
    vminpd   %xmm0, %xmm3, %xmm3         // min(f_{-1}, min(f_0, f_1))
    vmovsd   %xmm3, (%rdx)               // store flat[0]

    // If n == 1, we are done
    cmpq     $1, %rdi
    je       done

    // Loop for i = 1 to n-1
    // We already have f_{j-2}, f_{j-1}, f_j for j=1 (i=0 done).
    // For i=1, we need f_2 (j=2). Then flat[1] = min(f_0, f_1, f_2).
    // In general, at start of iteration for i, we have:
    //   xmm0 = f_{i-2} (f_{j-2})
    //   xmm1 = f_{i-1} (f_{j-1})
    //   xmm2 = f_i     (f_j)
    // and base pointer %r10 points to cell j = i+1? Wait:
    // After computing f_1, %r10 points to base for j=2 (since we added 56 after j=1).
    // So for i=1, we need f_2. %r10 is already at base for j=2.
    // We'll compute f for current %r10 (which is j = i+1), then compute flat[i] = min(f_{i-1}, f_i, f_{i+1}).
    // Then shift window.

    movq     $1, %rcx                    // i = 1
loop_i:
    // Compute f for current j (j = i+1)
    call     compute_f                   // result in xmm0 (f_{i+1})

    // flat[i] = min(f_{i-1}, f_i, f_{i+1})
    vminpd   %xmm2, %xmm0, %xmm3         // min(f_i, f_{i+1})
    vminpd   %xmm1, %xmm3, %xmm3         // min(f_{i-1}, ...)
    vmovsd   %xmm3, (%rdx, %rcx, 8)      // store flat[i]

    // Shift window: f_{i-2} = f_{i-1}; f_{i-1} = f_i; f_i = f_{i+1}
    vmovapd  %xmm1, %xmm0
    vmovapd  %xmm2, %xmm1
    vmovapd  %xmm0, %xmm2   // Wait, we need to move the new f (in xmm0 from compute_f) into xmm2.
    // Actually after compute_f, xmm0 holds f_{i+1}. We want:
    // new f_{i-2} = old f_{i-1} (xmm1)
    // new f_{i-1} = old f_i (xmm2)
    // new f_i = f_{i+1} (xmm0)
    vmovapd  %xmm1, %xmm3   // temp
    vmovapd  %xmm2, %xmm1
    vmovapd  %xmm0, %xmm2
    vmovapd  %xmm3, %xmm0   // xmm0 becomes old f_{i-1} (but we don't need it after shift? Actually we need xmm0 for next compute_f? compute_f uses xmm0 as output, but also uses other registers. It doesn't depend on xmm0 input. So we can just shift without saving xmm0? Let's reorder:
    // We have: xmm0 = f_{i+1} (new), xmm1 = f_{i-1}, xmm2 = f_i.
    // We want: xmm0 = f_{i-1} (old), xmm1 = f_i (old), xmm2 = f_{i+1} (new).
    // So: vmovapd %xmm1, %xmm3; vmovapd %xmm2, %xmm1; vmovapd %xmm0, %xmm2; vmovapd %xmm3, %xmm0.
    // But we can just use registers differently: keep f_{i-1} in xmm0, f_i in xmm1, f_{i+1} in xmm2? Let's restructure.

    // Let's restart the sliding window with clearer register assignment.
    // But we are already in the loop. Let's fix by using a different shift.

    // Actually, we can do:
    //   vmovapd %xmm1, %xmm3   // save f_{i-1}
    //   vmovapd %xmm2, %xmm1   // f_{i-1} = f_i
    //   vmovapd %xmm0, %xmm2   // f_i = f_{i+1}
    //   vmovapd %xmm3, %xmm0   // f_{i-2} = f_{i-1} (old)
    // But compute_f doesn't use xmm0 as input, so it's fine.

    // Increment base for next j
    addq     $56, %r10

    incq     %rcx
    cmpq     %rdi, %rcx
    jl       loop_i

done:
    vzeroupper
    leave
    ret

// compute_f: computes f_j for current base pointer in %r10
// Uses constants in xmm8-xmm15
// Returns result in xmm0
// Clobbers: xmm1-xmm7, xmm0
compute_f:
    // Load p_jm2 = base - 80
    vmovsd   -80(%r10), %xmm1
    // p_jm1 = base - 24
    vmovsd   -24(%r10), %xmm2
    // p_j = base + 32
    vmovsd   32(%r10), %xmm3
    // p_jp1 = base + 88
    vmovsd   88(%r10), %xmm4
    // p_jp2 = base + 144
    vmovsd   144(%r10), %xmm5
    // u_jm1 = base - 48
    vmovsd   -48(%r10), %xmm6
    // u_jp1 = base + 64
    vmovsd   64(%r10), %xmm7
    // gamma_j = base + 40
    vmovsd   40(%r10), %xmm0

    // Delta_p = |p_jp1 - p_jm1|
    vsubsd   %xmm2, %xmm4, %xmm4
    vandpd   %xmm15, %xmm4, %xmm4

    // denom_b = max(eta, |p_jp2 - p_jm2|)
    vsubsd   %xmm1, %xmm5, %xmm5
    vandpd   %xmm15, %xmm5, %xmm5
    vmaxsd   %xmm8, %xmm5, %xmm5

    // b = Delta_p / denom_b
    vdivsd   %xmm5, %xmm4, %xmm4

    // Z = Delta_p / (gamma_j * p_j)
    vmulsd   %xmm0, %xmm3, %xmm3
    vdivsd   %xmm3, %xmm4, %xmm3

    // a = clamp(8.5 - 10*b, 0, 1)
    vmulsd   %xmm12, %xmm4, %xmm4      // 10*b
    vsubsd   %xmm4, %xmm11, %xmm4      // 8.5 - 10*b
    vmaxsd   %xmm9, %xmm4, %xmm4       // max(0, ...)
    vminsd   %xmm10, %xmm4, %xmm4      // min(1, ...)

    // tmp = clamp(1.5 - 2*Z, 0, 1)
    vmulsd   %xmm14, %xmm3, %xmm3      // 2*Z
    vsubsd   %xmm3, %xmm13, %xmm3      // 1.5 - 2*Z
    vmaxsd   %xmm9, %xmm3, %xmm3       // max(0, ...)
    vminsd   %xmm10, %xmm3, %xmm3      // min(1, ...)

    // f_cond = max(a, tmp)
    vmaxsd   %xmm3, %xmm4, %xmm4

    // condition: u_jp1 < u_jm1
    vcomisd  %xmm7, %xmm6
    jb       cond_true
    // false: f = 1.0
    vmovapd  %xmm10, %xmm0
    ret
cond_true:
    vmovapd  %xmm4, %xmm0
    ret

.size spark_flattening, .-spark_flattening
