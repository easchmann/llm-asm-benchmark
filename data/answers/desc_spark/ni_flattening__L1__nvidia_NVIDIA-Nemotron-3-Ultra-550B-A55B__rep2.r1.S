.section .rodata
.align 16
abs_mask:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
c_1e_99:
    .double 1e-99
c_0_85:
    .double 0.85
c_0_10:
    .double 0.10
c_0_75:
    .double 0.75
c_0_50:
    .double 0.50
c_1_0:
    .double 1.0
c_0_0:
    .double 0.0

.section .text
.globl ni_flattening
.type ni_flattening, @function
ni_flattening:
    // Save callee-saved register r12
    pushq   %r12

    // Load constants into XMM registers
    movapd  abs_mask(%rip), %xmm8
    movsd   c_1e_99(%rip), %xmm13
    movsd   c_0_85(%rip), %xmm14
    movsd   c_0_10(%rip), %xmm15
    movsd   c_0_75(%rip), %xmm12
    movsd   c_0_50(%rip), %xmm11
    movsd   c_1_0(%rip), %xmm10
    movsd   c_0_0(%rip), %xmm9

    // Initialize pointers for p[-2] .. p[2]
    // rsi = q, rdi = n, rdx = flat
    leaq    32(%rsi), %r8      // p[-2] = q + 4*8
    leaq    88(%rsi), %r9      // p[-1] = q + 11*8
    leaq    144(%rsi), %r10    // p[0]  = q + 18*8
    leaq    200(%rsi), %r11    // p[1]  = q + 25*8
    leaq    256(%rsi), %r12    // p[2]  = q + 32*8

    // Check n (though n >= 1 per specification)
    testq   %rdi, %rdi
    jz      .Ldone

.Lloop:
    // d1 = |p[i+1] - p[i-1]|
    movsd   (%r11), %xmm0          // p[i+1]
    subsd   (%r9), %xmm0           // - p[i-1]
    andpd   %xmm8, %xmm0           // absolute value

    // d2 = |p[i+2] - p[i-2]|
    movsd   (%r12), %xmm1          // p[i+2]
    subsd   (%r8), %xmm1           // - p[i-2]
    andpd   %xmm8, %xmm1           // absolute value

    // gamma[i] * p[i]
    movsd   (%r10), %xmm3          // p[i]
    movsd   8(%r10), %xmm4         // gamma[i] (at p[i]+8)
    mulsd   %xmm4, %xmm3           // xmm3 = gamma[i] * p[i]

    // z = d1 / (gamma[i] * p[i])
    movapd  %xmm0, %xmm5           // copy d1
    divsd   %xmm3, %xmm5           // xmm5 = z

    // b = d1 / max(d2, 1e-99)
    maxsd   %xmm13, %xmm1          // max(d2, 1e-99)
    divsd   %xmm1, %xmm0           // xmm0 = b

    // a = max(0, min(1, (0.85 - b) / 0.10))
    movapd  %xmm14, %xmm1          // 0.85
    subsd   %xmm0, %xmm1           // 0.85 - b
    divsd   %xmm15, %xmm1          // (0.85 - b) / 0.10
    minsd   %xmm10, %xmm1          // min(1, ...)
    maxsd   %xmm9, %xmm1           // max(0, ...) -> a in xmm1

    // f = 1
    movapd  %xmm10, %xmm2          // f = 1.0

    // if u[i+1] < u[i]: update f
    // u[i]   = p[i]   - 24
    // u[i+1] = p[i+1] - 24
    movsd   -24(%r10), %xmm3       // u[i]
    movsd   -24(%r11), %xmm4       // u[i+1]
    ucomisd %xmm4, %xmm3           // compare u[i] and u[i+1]
    jbe     .Lskip_update          // skip if u[i+1] >= u[i] (CF=1 or ZF=1)

    // f = max(a, min(1, (0.75 - z) / 0.50))
    movapd  %xmm12, %xmm6          // 0.75
    subsd   %xmm5, %xmm6           // 0.75 - z
    divsd   %xmm11, %xmm6          // (0.75 - z) / 0.50
    minsd   %xmm10, %xmm6          // min(1, ...)
    maxsd   %xmm1, %xmm6           // max(a, ...) -> new f
    movapd  %xmm6, %xmm2           // f = new f

.Lskip_update:
    // flat[i] = min(1, f)
    minsd   %xmm10, %xmm2
    movsd   %xmm2, (%rdx)

    // Advance pointers by one cell (56 bytes = 7*8)
    addq    $56, %r8
    addq    $56, %r9
    addq    $56, %r10
    addq    $56, %r11
    addq    $56, %r12

    // Next output element
    addq    $8, %rdx

    // Decrement loop counter
    decq    %rdi
    jnz     .Lloop

.Ldone:
    popq    %r12
    ret

.size ni_flattening, .-ni_flattening
