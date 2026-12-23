.text
.globl spark_flattening
spark_flattening:
    // rdi = n
    // rsi = q
    // rdx = flat

    // Save callee-saved registers we will use
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    // Compute offsets:
    // q layout: 7 doubles per cell, cell i at q + 7*(i+3)*8
    // For neighbors: i-2, i-1, i, i+1, i+2 means offsets ±1, ±2 cells = ±7, ±14 doubles

    // We'll iterate i from 0 to n-1
    // For each i, we need values from cells i-2 .. i+2  (clamped at -3 .. n+2 valid)
    // Valid range guaranteed, so we can access directly.

    mov %rdi, %r14          // r14 = n
    test %r14, %r14
    jle .Lend               // if n <= 0, nothing to do

    // r15 = q base pointer
    mov %rsi, %r15
    // r13 = flat base pointer
    mov %rdx, %r13

    // Constants we'll need in XMM registers
    // eta = 1e-99 (as double)
    movq $0x038D7EA4C6800000, %rax   // bit pattern for ~1e-99 (double)
    movq %rax, %xmm15
    // 0.85 and 0.75
    movsd .Lc85(%rip), %xmm14       // 0.85
    movsd .Lc75(%rip), %xmm13       // 0.75
    movsd .Lc25(%rip), %xmm12       // 0.25
    movsd .Lc1(%rip), %xmm11        // 1.0

    // Process each i
    xor %r12, %r12          // i = 0

.Lloop:
    // For cell i, we need:
    //   f_{i-1}, f_i, f_{i+1} to compute flat_i = min of those
    // We'll compute f for each j in [i-1 .. i+1] using surrounding cells.

    // Since each f_j needs p_j, p_{j±1}, p_{j±2}, u_{j±1}, gamma_j
    // We can compute on the fly.

    // For j = i-1:
    lea -1(%r12), %rbx      // rbx = i-1
    call .compute_f          // returns in xmm0 = f_{i-1} (or maybe we keep in stack)
    movsd %xmm0, -8(%rsp)   // store f_{i-1} (Note: not safe? We'll just use temp regs)

    // For j = i:
    mov %r12, %rbx
    call .compute_f
    movsd %xmm0, -16(%rsp)  // f_i

    // For j = i+1:
    lea 1(%r12), %rbx
    call .compute_f
    movsd %xmm0, -24(%rsp)  // f_{i+1}

    // Now min of the three
    movsd -24(%rsp), %xmm0
    movsd -16(%rsp), %xmm1
    minsd %xmm1, %xmm0
    movsd -8(%rsp), %xmm1
    minsd %xmm1, %xmm0

    // store to flat[i]
    movsd %xmm0, (%r13,%r12,8)

    inc %r12
    cmp %r14, %r12
    jl .Lloop

.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

// Helper subroutine: compute f_j for cell index j (rbx)
// Uses r15 = q base, xmm13=0.75, xmm14=0.85, xmm12=0.25, xmm11=1.0, xmm15=eta
// Returns f_j in xmm0
.compute_f:
    // j = rbx
    // Need:
    //  p_{j-1}, p_j, p_{j+1}, p_{j±2}
    //  gamma_j
    //  u_{j-1}, u_{j+1}
    //  Compute Delta_p_j = |p_{j+1} - p_{j-1}|
    //  b_j = Delta_p_j / max(eta, |p_{j+2} - p_{j-2}|)
    //  Z_j = Delta_p_j / (gamma_j * p_j)
    //  a_j = max(0, min(1, (0.85 - b_j)/(0.85-0.75)))
    //  if u_{j+1} < u_{j-1}: f_j = max(a_j, min(1, (0.75 - Z_j)/(0.75-0.25)))
    //  else: f_j = 1.0

    // Compute indices in q:
    // cell k is at offset 7*(k+3) doubles => address = q + 56*(k+3)
    // For j, j-1, j+1, j-2, j+2

    // Load p_{j-1}, p_j, p_{j+1}, p_{j-2}, p_{j+2}
    // p is index 0 within each cell

    // Effective addresses:
    lea -3(%rbx), %rax      // k = j-3 for cell (j-3?) Actually careful: we need j-2, j-1, j, j+1, j+2
    // Correct: q cell number m is at q + 56*(m+3)
    // For j-2: m = j-2 => offset = 56*(j+1)
    // For j-1: m = j-1 => offset = 56*(j+2)
    // For j:   m = j   => offset = 56*(j+3)
    // For j+1: m = j+1 => offset = 56*(j+4)
    // For j+2: m = j+2 => offset = 56*(j+5)

    // We'll compute all 5 addresses in integer registers

    // Address for p_{j} = (p offset 0) => q + 56*(j+3)
    lea 3(%rbx), %rax       // j+3
    imul $56, %rax, %rax
    mov %r15, %rcx
    add %rax, %rcx          // rcx = &p_j

    movsd (%rcx), %xmm0     // p_j
    // p_{j-1}: offset = 56*(j+2)
    lea 2(%rbx), %rax
    imul $56, %rax, %rax
    mov %r15, %rdx
    add %rax, %rdx
    movsd (%rdx), %xmm1     // p_{j-1}
    // p_{j+1}: offset = 56*(j+4)
    lea 4(%rbx), %rax
    imul $56, %rax, %rax
    mov %r15, %rsi2
    add %rax, %rsi2
    movsd (%rsi2), %xmm2    // p_{j+1}

    // Delta_p = |p_{j+1} - p_{j-1}|
    subsd %xmm1, %xmm2      // p_{j+1} - p_{j-1}
    andpd .Labs_mask(%rip), %xmm2   // absolute value
    movsd %xmm2, %xmm3      // copy Delta_p

    // b_j: denominator = max(eta, |p_{j+2} - p_{j-2}|)
    // p_{j-2}: offset = 56*(j+1)
    lea 1(%rbx), %rax
    imul $56, %rax, %rax
    mov %r15, %rdx
    add %rax, %rdx
    movsd (%rdx), %xmm4     // p_{j-2}
    // p_{j+2}: offset = 56*(j+5)
    lea 5(%rbx), %rax
    imul $56, %rax, %rax
    mov %r15, %rsi2
    add %rax, %rsi2
    movsd (%rsi2), %xmm5    // p_{j+2}

    subsd %xmm4, %xmm5      // p_{j+2} - p_{j-2}
    andpd .Labs_mask(%rip), %xmm5
    maxsd %xmm15, %xmm5     // max with eta
    // Now divide Delta_p / denominator
    divsd %xmm5, %xmm3      // b_j in xmm3

    // Z_j = Delta_p / (gamma_j * p_j)
    // gamma_j at offset 5 within cell
    movsd 40(%rcx), %xmm4   // gamma_j (offset 5*8=40)
    mulsd %xmm0, %xmm4      // gamma_j * p_j
    divsd %xmm4, %xmm2      // Z_j in xmm2 (Delta_p / (gamma_j*p_j))

    // a_j = max(0, min(1, (0.85 - b_j)/(0.85-0.75)))
    movsd %xmm14, %xmm5     // 0.85
    subsd %xmm3, %xmm5      // (0.85 - b_j)
    movsd .Lden1(%rip), %xmm6  // 0.10 (0.85-0.75)
    divsd %xmm6, %xmm5      // (0.85-b_j)/0.10
    // clamp to [0,1]
    xorpd %xmm7, %xmm7      // 0.0
    maxsd %xmm7, %xmm5
    minsd %xmm11, %xmm5     // a_j in xmm5

    // Now check u_{j+1} < u_{j-1}
    // u is index 1 in each cell
    // u_{j-1} at offset (1*8) within cell j-1 => address = rdx + 8
    // u_{j+1} at offset (1*8) within cell j+1 => address = rsi2 + 8
    movsd 8(%rdx), %xmm6    // u_{j-1}
    movsd 8(%rsi2), %xmm7   // u_{j+1}
    ucomisd %xmm6, %xmm7    // compare u_{j+1} with u_{j-1}
    jae .Lf_one             // if not (u_{j+1} < u_{j-1}) => f_j = 1.0

    // u_{j+1} < u_{j-1}
    // f_j = max(a_j, min(1, (0.75 - Z_j)/(0.75-0.25)))
    movsd %xmm13, %xmm6     // 0.75
    subsd %xmm2, %xmm6      // (0.75 - Z_j)
    movsd .Lden2(%rip), %xmm7  // 0.50 (0.75-0.25)
    divsd %xmm7, %xmm6      // (0.75 - Z_j)/0.50
    // clamp min with 1
    minsd %xmm11, %xmm6
    // then max with a_j
    maxsd %xmm5, %xmm6      // f_j = max(a_j, min(1,...))
    movsd %xmm6, %xmm0
    ret

.Lf_one:
    movsd %xmm11, %xmm0     // f_j = 1.0
    ret

.section .rodata
.align 16
.Labs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
.align 8
.Lc85: .double 0.85
.Lc75: .double 0.75
.Lc25: .double 0.25
.Lc1:  .double 1.0
.Lden1: .double 0.10   // 0.85-0.75
.Lden2: .double 0.50   // 0.75-0.25
