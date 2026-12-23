.section .rodata
.align 16
const_sign_mask: .quad 0x7fffffffffffffff, 0x7fffffffffffffff
const_1e_99:     .double 1e-99
const_0p0:       .double 0.0
const_0p10:      .double 0.10
const_0p50:      .double 0.50
const_0p75:      .double 0.75
const_0p85:      .double 0.85
const_1p0:       .double 1.0

.section .text
.globl ni_flattening
.type ni_flattening, @function
.align 16
ni_flattening:
    // Save callee-saved XMM registers (xmm8-xmm15)
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $128, %rsp
    movapd  %xmm8,  0(%rsp)
    movapd  %xmm9,  16(%rsp)
    movapd  %xmm10, 32(%rsp)
    movapd  %xmm11, 48(%rsp)
    movapd  %xmm12, 64(%rsp)
    movapd  %xmm13, 80(%rsp)
    movapd  %xmm14, 96(%rsp)
    movapd  %xmm15, 112(%rsp)

    // Arguments: rdi = n, rsi = q, rdx = flat
    movq    %rdi, %rcx                // loop counter = n
    movq    %rsi, %r10                // r10 = q
    movq    %rdx, %r11                // r11 = flat
    leaq    112(%r10), %r10           // base = q + 56*2 (cell index 2 for i=0)

    // Load constants into xmm8-xmm15
    movsd   const_0p0(%rip),    %xmm8
    movsd   const_1p0(%rip),    %xmm9
    movsd   const_0p50(%rip),   %xmm10
    movsd   const_0p75(%rip),   %xmm11
    movsd   const_0p85(%rip),   %xmm12
    movsd   const_0p10(%rip),   %xmm13
    movsd   const_1e_99(%rip),  %xmm14
    movapd  const_sign_mask(%rip), %xmm15   // mask for fabs (abs for double)

    testq   %rcx, %rcx
    jle     .Lend

.Lloop:
    // Load pressures and velocities for cell i and neighbors
    // base points to cell i (7 doubles = 56 bytes)
    // p at offset 32, u at offset 8, gamma at offset 40
    movsd   -80(%r10),  %xmm0    // p[i-2]
    movsd   -24(%r10),  %xmm1    // p[i-1]
    movsd   32(%r10),   %xmm2    // p[i]
    movsd   88(%r10),   %xmm3    // p[i+1]
    movsd   144(%r10),  %xmm4    // p[i+2]
    movsd   8(%r10),    %xmm5    // u[i]
    movsd   64(%r10),   %xmm6    // u[i+1]
    movsd   40(%r10),   %xmm7    // gamma[i]

    // d2 = |p[i+2] - p[i-2]|
    subsd   %xmm0, %xmm4
    andpd   %xmm15, %xmm4         // xmm4 = d2

    // d1 = |p[i+1] - p[i-1]|
    subsd   %xmm1, %xmm3
    andpd   %xmm15, %xmm3         // xmm3 = d1

    // keep d1 in xmm0 for later use in z
    movapd  %xmm3, %xmm0          // xmm0 = d1

    // b = d1 / max(d2, 1e-99)
    maxsd   %xmm14, %xmm4         // xmm4 = max(d2, 1e-99)
    divsd   %xmm4, %xmm0          // xmm0 = b

    // z = d1 / (gamma[i] * p[i])
    mulsd   %xmm2, %xmm7          // xmm7 = gamma[i] * p[i]
    divsd   %xmm7, %xmm3          // xmm3 = z

    // a = max(0, min(1, (0.85 - b) / 0.10))
    movapd  %xmm12, %xmm1         // 0.85
    subsd   %xmm0, %xmm1          // 0.85 - b
    divsd   %xmm13, %xmm1         // / 0.10
    minsd   %xmm9, %xmm1          // min(..., 1.0)
    maxsd   %xmm8, %xmm1          // max(..., 0.0)  -> a in xmm1

    // condition: if u[i+1] < u[i]
    cmpltsd %xmm5, %xmm6          // xmm6 = mask (all 1s if true)

    // tmp2 = (0.75 - z) / 0.50
    movapd  %xmm11, %xmm5         // 0.75
    subsd   %xmm3, %xmm5          // 0.75 - z
    divsd   %xmm10, %xmm5         // / 0.50

    // f = max(a, min(1, tmp2))
    minsd   %xmm9, %xmm5          // min(tmp2, 1)
    maxsd   %xmm1, %xmm5          // max(a, ...) -> candidate f in xmm5

    // blend: f = (condition) ? candidate_f : 1.0
    andpd   %xmm6, %xmm5          // keep candidate_f where condition true
    andnpd  %xmm9, %xmm6          // xmm6 = 1.0 where condition false
    orpd    %xmm6, %xmm5          // xmm5 = f

    // flat[i] = min(1, f)
    minsd   %xmm9, %xmm5

    // store result
    movsd   %xmm5, (%r11)

    // advance pointers
    addq    $56, %r10             // next cell
    addq    $8, %r11              // next flat element
    decq    %rcx
    jnz     .Lloop

.Lend:
    // Restore callee-saved XMM registers
    movapd  0(%rsp),  %xmm8
    movapd  16(%rsp), %xmm9
    movapd  32(%rsp), %xmm10
    movapd  48(%rsp), %xmm11
    movapd  64(%rsp), %xmm12
    movapd  80(%rsp), %xmm13
    movapd  96(%rsp), %xmm14
    movapd  112(%rsp), %xmm15
    addq    $128, %rsp
    popq    %rbp
    ret
.size ni_flattening, .-ni_flattening
