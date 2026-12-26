.section .rodata
.align 16
const_sign_mask: .quad 0x7fffffffffffffff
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
    // rdi = n, rsi = q, rdx = flat
    // caller-saved registers: rcx, r10, r11, xmm0-xmm15
    mov     rcx, rdi                // loop counter = n
    mov     r10, rsi                // r10 = q
    mov     r11, rdx                // r11 = flat
    lea     r10, [r10 + 112]        // base = q + 56*2 (cell index 2 for i=0)

    // load constants into xmm8-xmm15
    movsd   xmm8,  const_0p0(%rip)
    movsd   xmm9,  const_1p0(%rip)
    movsd   xmm10, const_0p50(%rip)
    movsd   xmm11, const_0p75(%rip)
    movsd   xmm12, const_0p85(%rip)
    movsd   xmm13, const_0p10(%rip)
    movsd   xmm14, const_1e_99(%rip)
    movapd  xmm15, const_sign_mask(%rip)   // mask for fabs

    test    rcx, rcx
    jle     .Lend

.Lloop:
    // Load pressures and velocities for cell i and neighbors
    // base points to cell i (7 doubles = 56 bytes)
    // p at offset 32, u at offset 8, gamma at offset 40
    movsd   xmm0, [r10 - 80]    // p[i-2]
    movsd   xmm1, [r10 - 24]    // p[i-1]
    movsd   xmm2, [r10 + 32]    // p[i]
    movsd   xmm3, [r10 + 88]    // p[i+1]
    movsd   xmm4, [r10 + 144]   // p[i+2]
    movsd   xmm5, [r10 + 8]     // u[i]
    movsd   xmm6, [r10 + 64]    // u[i+1]
    movsd   xmm7, [r10 + 40]    // gamma[i]

    // d2 = |p[i+2] - p[i-2]|
    subsd   xmm4, xmm0
    andpd   xmm4, xmm15         // xmm4 = d2

    // d1 = |p[i+1] - p[i-1]|
    subsd   xmm3, xmm1
    andpd   xmm3, xmm15         // xmm3 = d1

    // keep d1 in xmm0 for later use in z
    movapd  xmm0, xmm3          // xmm0 = d1

    // b = d1 / max(d2, 1e-99)
    maxsd   xmm4, xmm14         // xmm4 = max(d2, 1e-99)
    divsd   xmm0, xmm4          // xmm0 = b

    // z = d1 / (gamma[i] * p[i])
    mulsd   xmm7, xmm2          // xmm7 = gamma[i] * p[i]
    divsd   xmm3, xmm7          // xmm3 = z

    // a = max(0, min(1, (0.85 - b) / 0.10))
    movapd  xmm1, xmm12         // 0.85
    subsd   xmm1, xmm0          // 0.85 - b
    divsd   xmm1, xmm13         // / 0.10
    minsd   xmm1, xmm9          // min(..., 1.0)
    maxsd   xmm1, xmm8          // max(..., 0.0)  -> a in xmm1

    // condition: if u[i+1] < u[i]
    cmpltsd xmm6, xmm5          // xmm6 = mask (all 1s if true)

    // tmp2 = (0.75 - z) / 0.50
    movapd  xmm5, xmm11         // 0.75
    subsd   xmm5, xmm3          // 0.75 - z
    divsd   xmm5, xmm10         // / 0.50

    // f = max(a, min(1, tmp2))
    minsd   xmm5, xmm9          // min(tmp2, 1)
    maxsd   xmm5, xmm1          // max(a, ...) -> candidate f in xmm5

    // blend: f = (condition) ? candidate_f : 1.0
    andpd   xmm5, xmm6          // keep candidate_f where condition true
    andnpd  xmm6, xmm9          // xmm6 = 1.0 where condition false
    orpd    xmm5, xmm6          // xmm5 = f

    // flat[i] = min(1, f)
    minsd   xmm5, xmm9

    // store result
    movsd   [r11], xmm5

    // advance pointers
    add     r10, 56             // next cell
    add     r11, 8              // next flat element
    dec     rcx
    jnz     .Lloop

.Lend:
    ret
.size ni_flattening, .-ni_flattening
