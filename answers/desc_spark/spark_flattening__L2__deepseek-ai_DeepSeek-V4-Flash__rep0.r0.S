    .text
    .globl spark_flattening
    .type spark_flattening, @function

// void spark_flattening(long n, const double *q, double *flat)
// rdi = n, rsi = q, rdx = flat

spark_flattening:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp          // allocate local space

    // Save callee-saved registers
    movq    %rbx, -8(%rbp)
    movq    %r12, -16(%rbp)
    movq    %r13, -24(%rbp)
    movq    %r14, -32(%rbp)
    movq    %r15, -40(%rbp)

    // r8 = n
    movq    %rdi, %r8
    // r9 = q
    movq    %rsi, %r9
    // r10 = flat
    movq    %rdx, %r10

    // We'll loop over i from 0 to n-1.
    // For each i, compute indices j = i-1, i, i+1 in cell space.
    // Use r11 = i (loop counter), r12 = n

    movq    %r8, %r12
    xorq    %r11, %r11

    // Constants we'll reuse:
    // 0.85, 0.75, 0.25, 1e-99, min/max constants

    // Loopp start
.Lloop:
    cmpq    %r12, %r11
    jge     .Lend

    // Compute q pointer offsets for required cells:
    // Cell indices needed: i-2, i-1, i, i+1, i+2
    // but for f_j we need j-2..j+2 for j = i-1, i, i+1
    // So global index range: i-3, i-2, i-1, i, i+1, i+2, i+3

    // We will compute f_{i-1}, f_i, f_{i+1} and take min.

    // We'll load q for cells i-3..i+3 (7 cells)
    // Each cell is 7 doubles = 56 bytes.
    // q base = r9, cell k is at r9 + (k+3)*56

    // Cell indices relative to i:
    // i-3: idx = -3
    // i-2: idx = -2
    // i-1: idx = -1
    // i  : idx =  0
    // i+1: idx =  1
    // i+2: idx =  2
    // i+3: idx =  3

    // We'll load each needed q separately due to complexity.

    // Let's compute pointer for each cell:
    // cell_base = r9 + (i + offset + 3)*56
    // We have r11 = i

    // We'll use r13 as scratch pointer.

    // To simplify, store pointers for indices -3..+3 in local array.
    leaq    -64(%rbp), %r13   // local space for 7 pointers
    // offset = 0 -> cell i-3
    movq    %r11, %rax
    subq    $3, %rax
    addq    $3, %rax          // i-3 +3 = i
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 0(%r13)

    // offset = 1 -> i-2
    movq    %r11, %rax
    subq    $2, %rax
    addq    $3, %rax          // i+1
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 8(%r13)

    // offset = 2 -> i-1
    movq    %r11, %rax
    subq    $1, %rax
    addq    $3, %rax          // i+2
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 16(%r13)

    // offset = 3 -> i
    movq    %r11, %rax
    addq    $3, %rax          // i+3
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 24(%r13)

    // offset = 4 -> i+1
    movq    %r11, %rax
    addq    $1, %rax
    addq    $3, %rax          // i+4
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 32(%r13)

    // offset = 5 -> i+2
    movq    %r11, %rax
    addq    $2, %rax
    addq    $3, %rax          // i+5
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 40(%r13)

    // offset = 6 -> i+3
    movq    %r11, %rax
    addq    $3, %rax
    addq    $3, %rax          // i+6
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 48(%r13)

    // Now compute f for j = i-1, i, i+1

    // We'll compute f(i-1), f(i), f(i+1) and min.

    // Helper macro/function: we'll do it three times.

    // First compute for j = i-1 (which is offset index 2)
    // Need cells: j-2 = i-3, j-1=i-2, j=i-1, j+1=i, j+2=i+1
    // So from our pointers: offsets 0,1,2,3,4

    // Compute Delta p_j = |p_{j+1} - p_{j-1}|
    // p index = 4 (pressure is double index 4? Actually order: density(0), vx(1), vy(2), vz(3), pressure(4), gamma(5), energy(6))
    // Load p_{j-1} from cell i-2 (offset 1) and p_{j+1} from cell i (offset 3)
    movq    8(%r13), %rax     // cell i-2
    movsd   32(%rax), %xmm0   // p_{i-2} (pressure)
    movq    24(%r13), %rax    // cell i
    movsd   32(%rax), %xmm1   // p_i
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1   // |p_{i} - p_{i-2}|

    // Store Delta p in xmm2 temporarily
    movapd  %xmm1, %xmm2

    // Compute b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    // |p_{j+2} - p_{j-2}| = |p_{i+1} - p_{i-3}|
    movq    0(%r13), %rax     // cell i-3
    movsd   32(%rax), %xmm0   // p_{i-3}
    movq    32(%r13), %rax    // cell i+1
    movsd   32(%rax), %xmm3   // p_{i+1}
    subsd   %xmm0, %xmm3
    andpd   .Labsmask(%rip), %xmm3   // |p_{i+1} - p_{i-3}|
    // max(eta, that)
    movsd   .Leta(%rip), %xmm0
    maxsd   %xmm3, %xmm0      // max(eta, |...|)
    // b = Delta / max
    divsd   %xmm0, %xmm2      // xmm2 = b_j

    // Z_j = Delta p_j / (gamma_j * p_j)
    // gamma index = 5, p index = 4 in cell j (i-1)
    movq    16(%r13), %rax    // cell i-1
    movsd   40(%rax), %xmm0   // gamma_{i-1}
    movsd   32(%rax), %xmm1   // p_{i-1}
    mulsd   %xmm1, %xmm0      // gamma * p
    movapd  %xmm2, %xmm3      // save b for later
    // Delta p is in xmm1? We stored Delta in xmm2 but we need original Delta: load again
    movq    8(%r13), %rax
    movsd   32(%rax), %xmm1
    movq    24(%r13), %rax
    movsd   32(%rax), %xmm4
    subsd   %xmm1, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    divsd   %xmm0, %xmm4      // xmm4 = Z_j

    // a_j = max(0, min(1, (0.85 - b_j) / (0.85 - 0.75)))
    // (0.85 - b) / 0.10
    movsd   .Lc85(%rip), %xmm0
    subsd   %xmm2, %xmm0
    divsd   .Lc10(%rip), %xmm0
    // clamp to [0,1]
    xorps   %xmm1, %xmm1      // 0.0
    maxsd   %xmm1, %xmm0
    movsd   .Lc1(%rip), %xmm1
    minsd   %xmm1, %xmm0      // xmm0 = a_j

    // f_j = max(a_j, min(1, (0.75 - Z_j) / (0.75 - 0.25))) if u_{j+1} < u_{j-1}
    // u = vx (index 1)
    // u_{j-1} = u_{i-2} (cell offset 1)
    // u_{j+1} = u_i (cell offset 3)
    movq    8(%r13), %rax
    movsd   8(%rax), %xmm2    // u_{i-2}
    movq    24(%r13), %rax
    movsd   8(%rax), %xmm3    // u_i
    ucomisd %xmm2, %xmm3      // compare u_i < u_{i-2}? Actually need u_{j+1} < u_{j-1}, so u_i < u_{i-2}
    jnb     .Lf_equal1        // if not (u_i < u_{i-2}), f=1

    // compute (0.75 - Z) / 0.50
    movsd   .Lc75(%rip), %xmm2
    subsd   %xmm4, %xmm2
    divsd   .Lc50(%rip), %xmm2
    xorps   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   .Lc1(%rip), %xmm3
    minsd   %xmm3, %xmm2      // xmm2 = min(1, ...)
    maxsd   %xmm0, %xmm2      // max(a_j, xmm2) -> f_j
    jmp     .Lstore_f1

.Lf_equal1:
    movsd   .Lc1(%rip), %xmm2
.Lstore_f1:
    // xmm2 holds f_{i-1}
    // Save it to local var
    movsd   %xmm2, -48(%rbp)

    // Now compute f_i (j=i) using offsets 1,2,3,4,5
    // Delta p_i = |p_{i+1} - p_{i-1}|
    movq    16(%r13), %rax
    movsd   32(%rax), %xmm0   // p_{i-1}
    movq    32(%r13), %rax
    movsd   32(%rax), %xmm1   // p_{i+1}
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1
    movapd  %xmm1, %xmm2      // store Delta

    // b_i = Delta / max(eta, |p_{i+2} - p_{i-2}|)
    movq    8(%r13), %rax
    movsd   32(%rax), %xmm0   // p_{i-2}
    movq    40(%r13), %rax
    movsd   32(%rax), %xmm3   // p_{i+2}
    subsd   %xmm0, %xmm3
    andpd   .Labsmask(%rip), %xmm3
    movsd   .Leta(%rip), %xmm0
    maxsd   %xmm3, %xmm0
    divsd   %xmm0, %xmm2      // xmm2 = b_i

    // Z_i = Delta / (gamma_i * p_i)
    movq    24(%r13), %rax
    movsd   40(%rax), %xmm0   // gamma_i
    movsd   32(%rax), %xmm1   // p_i
    mulsd   %xmm1, %xmm0
    movapd  %xmm2, %xmm3      // save b_i
    movq    16(%r13), %rax
    movsd   32(%rax), %xmm1
    movq    32(%r13), %rax
    movsd   32(%rax), %xmm4
    subsd   %xmm1, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    divsd   %xmm0, %xmm4      // xmm4 = Z_i

    // a_i
    movsd   .Lc85(%rip), %xmm0
    subsd   %xmm2, %xmm0
    divsd   .Lc10(%rip), %xmm0
    xorps   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lc1(%rip), %xmm1
    minsd   %xmm1, %xmm0      // a_i

    // Check u_{i+1} < u_{i-1}
    movq    16(%r13), %rax
    movsd   8(%rax), %xmm2    // u_{i-1}
    movq    32(%r13), %rax
    movsd   8(%rax), %xmm3    // u_{i+1}
    ucomisd %xmm2, %xmm3
    jnb     .Lf_equal2

    movsd   .Lc75(%rip), %xmm2
    subsd   %xmm4, %xmm2
    divsd   .Lc50(%rip), %xmm2
    xorps   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   .Lc1(%rip), %xmm3
    minsd   %xmm3, %xmm2
    maxsd   %xmm0, %xmm2
    jmp     .Lstore_f2

.Lf_equal2:
    movsd   .Lc1(%rip), %xmm2
.Lstore_f2:
    movsd   %xmm2, -56(%rbp)

    // Now compute f_{i+1} (j=i+1) using offsets 2,3,4,5,6
    // Delta p_{i+1} = |p_{i+2} - p_i|
    movq    24(%r13), %rax
    movsd   32(%rax), %xmm0   // p_i
    movq    40(%r13), %rax
    movsd   32(%rax), %xmm1   // p_{i+2}
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1
    movapd  %xmm1, %xmm2

    // b_{i+1} = Delta / max(eta, |p_{i+3} - p_{i-1}|)
    movq    16(%r13), %rax
    movsd   32(%rax), %xmm0   // p_{i-1}
    movq    48(%r13), %rax
    movsd   32(%rax), %xmm3   // p_{i+3}
    subsd   %xmm0, %xmm3
    andpd   .Labsmask(%rip), %xmm3
    movsd   .Leta(%rip), %xmm0
    maxsd   %xmm3, %xmm0
    divsd   %xmm0, %xmm2

    // Z_{i+1} = Delta / (gamma_{i+1} * p_{i+1})
    movq    32(%r13), %rax
    movsd   40(%rax), %xmm0   // gamma_{i+1}
    movsd   32(%rax), %xmm1   // p_{i+1}
    mulsd   %xmm1, %xmm0
    movapd  %xmm2, %xmm3      // save b
    movq    24(%r13), %rax
    movsd   32(%rax), %xmm1
    movq    40(%r13), %rax
    movsd   32(%rax), %xmm4
    subsd   %xmm1, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    divsd   %xmm0, %xmm4

    // a_{i+1}
    movsd   .Lc85(%rip), %xmm0
    subsd   %xmm2, %xmm0
    divsd   .Lc10(%rip), %xmm0
    xorps   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lc1(%rip), %xmm1
    minsd   %xmm1, %xmm0

    // u_{i+2} < u_i
    movq    24(%r13), %rax
    movsd   8(%rax), %xmm2    // u_i
    movq    40(%r13), %rax
    movsd   8(%rax), %xmm3    // u_{i+2}
    ucomisd %xmm2, %xmm3
    jnb     .Lf_equal3

    movsd   .Lc75(%rip), %xmm2
    subsd   %xmm4, %xmm2
    divsd   .Lc50(%rip), %xmm2
    xorps   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   .Lc1(%rip), %xmm3
    minsd   %xmm3, %xmm2
    maxsd   %xmm0, %xmm2
    jmp     .Lstore_f3

.Lf_equal3:
    movsd   .Lc1(%rip), %xmm2
.Lstore_f3:
    // xmm2 = f_{i+1}

    // Take min of f_{i-1}, f_i, f_{i+1}
    movsd   -48(%rbp), %xmm0
    minsd   -56(%rbp), %xmm0
    minsd   %xmm2, %xmm0

    // Store result flat[i]
    movq    %r10, %rax
    imulq   $8, %r11, %rcx
    addq    %rcx, %rax
    movsd   %xmm0, (%rax)

    // increment i
    incq    %r11
    jmp     .Lloop

.Lend:
    // Restore callee-saved
    movq    -8(%rbp), %rbx
    movq    -16(%rbp), %r12
    movq    -24(%rbp), %r13
    movq    -32(%rbp), %r14
    movq    -40(%rbp), %r15
    leave
    ret

    .section .rodata
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0
.Leta:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lc10:
    .double 0.10
.Lc50:
    .double 0.50
.Lc1:
    .double 1.0
    .size spark_flattening, .-spark_flattening
