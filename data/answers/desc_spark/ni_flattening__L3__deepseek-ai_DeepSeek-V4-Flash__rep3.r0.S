    .text
    .globl ni_flattening
    .type ni_flattening, @function

// void ni_flattening(long n, const double *q, double *flat)
// rdi = n, rsi = q, rdx = flat

ni_flattening:
    // Save callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %rbp

    // rbx = n
    mov %rdi, %rbx
    // r12 = q
    mov %rsi, %r12
    // r13 = flat
    mov %rdx, %r13

    // i = 0
    xor %r14, %r14

    // Constants we'll use
    // 1.0
    movsd .L_1_0(%rip), %xmm15
    // 0.85
    movsd .L_0_85(%rip), %xmm14
    // 0.75
    movsd .L_0_75(%rip), %xmm13
    // 0.10
    movsd .L_0_10(%rip), %xmm12
    // 0.50
    movsd .L_0_50(%rip), %xmm11
    // 1e-99
    movsd .L_e_minus_99(%rip), %xmm10

.L_loop:
    // if i >= n, exit
    cmp %rbx, %r14
    jge .L_done

    // Load pressures:
    // p[i-1] = q[7*(i+1) + 4]  (since cell index i-1 -> q index 7*((i-1)+2)=7*(i+1))
    // p[i+1] = q[7*(i+3) + 4]
    // p[i-2] = q[7*(i) + 4]
    // p[i+2] = q[7*(i+4) + 4]
    // p[i]   = q[7*(i+2) + 4]
    // xvel[i] = q[7*(i+2) + 1]
    // xvel[i+1]= q[7*(i+3) + 1]
    // gamma[i] = q[7*(i+2) + 5]

    // Compute base index for cell i: 7*(i+2) = 14*i + 28? Better compute with lea
    mov %r14, %rax
    imul $7, %rax, %rax        // 7*i
    add $14, %rax              // 7*(i+2)

    // p[i-1] index = 7*(i+1) = 7*i + 7, +4 => 7*i+11
    mov %rax, %r15
    sub $7, %r15               // 7*i + 7
    add $4, %r15               // 7*i + 11
    movsd (%r12,%r15,8), %xmm0

    // p[i+1] index = 7*i+21+4 = 7*i+25
    mov %rax, %r15
    add $7, %r15               // 7*i+21
    add $4, %r15               // 7*i+25
    movsd (%r12,%r15,8), %xmm1

    // d = |p[i+1] - p[i-1]|
    subsd %xmm0, %xmm1
    // abs
    movapd %xmm1, %xmm2
    andpd .L_abs_mask(%rip), %xmm2
    movapd %xmm2, %xmm1        // d in xmm1

    // p[i-2] index = 7*i+4
    mov %rax, %r15
    sub $14, %r15
    add $4, %r15
    movsd (%r12,%r15,8), %xmm0

    // p[i+2] index = 7*i+28+4 = 7*i+32
    mov %rax, %r15
    add $14, %r15
    add $4, %r15
    movsd (%r12,%r15,8), %xmm2

    // denominator = |p[i+2] - p[i-2]|
    subsd %xmm0, %xmm2
    andpd .L_abs_mask(%rip), %xmm2

    // clamp denominator to >= 1e-99
    maxsd %xmm10, %xmm2

    // b = d / denominator
    divsd %xmm2, %xmm1        // b in xmm1

    // z = d / (gamma * p[i])
    // gamma[i] index = 7*i+14+5 = 7*i+19
    mov %rax, %r15
    add $5, %r15
    movsd (%r12,%r15,8), %xmm3

    // p[i] index = 7*i+14+4 = 7*i+18
    mov %rax, %r15
    add $4, %r15
    movsd (%r12,%r15,8), %xmm4

    mulsd %xmm4, %xmm3        // gamma*p[i]
    // divide d (still in xmm1, save separately)
    movapd %xmm1, %xmm5       // save d
    divsd %xmm3, %xmm5        // z in xmm5

    // (0.85 - b)/0.10, clamped [0,1]
    movapd %xmm14, %xmm6
    subsd %xmm1, %xmm6
    divsd %xmm12, %xmm6
    // clamp to [0,1]
    movapd %xmm6, %xmm7
    xorpd %xmm8, %xmm8
    xorpd %xmm9, %xmm9
    movsd .L_1_0(%rip), %xmm9
    maxsd %xmm8, %xmm7
    minsd %xmm9, %xmm7        // term1 in xmm7

    // (0.75 - z)/0.50, capped at 1
    movapd %xmm13, %xmm8
    subsd %xmm5, %xmm8
    divsd %xmm11, %xmm8
    // clamp to [0,1]
    xorpd %xmm9, %xmm9
    maxsd %xmm9, %xmm8
    movsd .L_1_0(%rip), %xmm9
    minsd %xmm9, %xmm8        // term2 in xmm8

    // take larger
    maxsd %xmm7, %xmm8

    // Check condition: xvel[i+1] < xvel[i] ?
    // xvel[i] index = 7*i+14+1 = 7*i+15
    mov %rax, %r15
    add $1, %r15
    movsd (%r12,%r15,8), %xmm0

    // xvel[i+1] index = 7*i+21+1 = 7*i+22
    mov %rax, %r15
    add $8, %r15
    movsd (%r12,%r15,8), %xmm1  // temp

    comisd %xmm0, %xmm1
    jae .L_set_one

    // xvel[i+1] < xvel[i] => use computed flatten
    movapd %xmm8, %xmm0
    jmp .L_store

.L_set_one:
    movsd .L_1_0(%rip), %xmm0

.L_store:
    // store flat[i]
    movsd %xmm0, (%r13,%r14,8)

    // i++
    inc %r14
    jmp .L_loop

.L_done:
    pop %rbp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .section .rodata
.L_1_0:      .double 1.0
.L_0_85:     .double 0.85
.L_0_75:     .double 0.75
.L_0_10:     .double 0.10
.L_0_50:     .double 0.50
.L_e_minus_99: .double 1e-99
.L_abs_mask: .quad 0x7fffffffffffffff
    .size ni_flattening, .-ni_flattening
