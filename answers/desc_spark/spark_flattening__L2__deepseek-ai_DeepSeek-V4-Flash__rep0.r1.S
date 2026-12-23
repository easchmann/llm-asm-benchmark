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
    // Use r11 = i (loop counter), r12 = n

    movq    %r8, %r12
    xorq    %r11, %r11

.Lloop:
    cmpq    %r12, %r11
    jge     .Lend

    // Compute q pointers for cells i-3 .. i+3
    // Each cell is 7 doubles = 56 bytes
    // q base = r9, cell k at r9 + (k+3)*56

    // Store pointers in local array at -64(%rbp) .. -16(%rbp)
    // Actually we'll allocate 7 pointers in local space
    leaq    -64(%rbp), %r13   // pointer to local array

    // offset = -3 -> cell i-3
    movq    %r11, %rax
    subq    $3, %rax
    addq    $3, %rax          // i-3+3 = i
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 0(%r13)

    // offset = -2 -> cell i-2
    movq    %r11, %rax
    subq    $2, %rax
    addq    $3, %rax          // i+1
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 8(%r13)

    // offset = -1 -> cell i-1
    movq    %r11, %rax
    subq    $1, %rax
    addq    $3, %rax          // i+2
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 16(%r13)

    // offset = 0 -> cell i
    movq    %r11, %rax
    addq    $3, %rax          // i+3
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 24(%r13)

    // offset = +1 -> cell i+1
    movq    %r11, %rax
    addq    $1, %rax
    addq    $3, %rax          // i+4
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 32(%r13)

    // offset = +2 -> cell i+2
    movq    %r11, %rax
    addq    $2, %rax
    addq    $3, %rax          // i+5
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 40(%r13)

    // offset = +3 -> cell i+3
    movq    %r11, %rax
    addq    $3, %rax
    addq    $3, %rax          // i+6
    imulq   $56, %rax, %rcx
    leaq    (%r9,%rcx), %rcx
    movq    %rcx, 48(%r13)

    // ========== Compute f_{i-1} (j = i-1) ==========
    // Need cells offsets 0,1,2,3,4
    // Delta p = |p_{i} - p_{i-2}|
    movq    8(%r13), %rax     // cell i-2
    movsd   32(%rax), %xmm0   // p_{i-2}
    movq    24(%r13), %rax    // cell i
    movsd   32(%rax), %xmm1   // p_i
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1   // |p_i - p_{i-2}|
    movapd  %xmm1, %xmm2      // Delta p

    // b = Delta / max(eta, |p_{i+1} - p_{i-3}|)
    movq    0(%r13), %rax     // cell i-3
    movsd   32(%rax), %xmm0   // p_{i-3}
    movq    32(%r13), %rax    // cell i+1
    movsd   32(%rax), %xmm3   // p_{i+1}
    subsd   %xmm0, %xmm3
    andpd   .Labsmask(%rip), %xmm3
    movsd   .Leta(%rip), %xmm0
    maxsd   %xmm3, %xmm0      // max(eta, denom)
    divsd   %xmm0, %xmm2      // xmm2 = b

    // Z = Delta / (gamma_{i-1} * p_{i-1})
    movq    16(%r13), %rax    // cell i-1
    movsd   40(%rax), %xmm0   // gamma
    movsd   32(%rax), %xmm1   // p
    mulsd   %xmm1, %xmm0      // gamma*p
    // Delta p still in xmm2? no, we need original Delta. Reload:
    movq    8(%r13), %rax
    movsd   32(%rax), %xmm1   // p_{i-2}
    movq    24(%r13), %rax
    movsd   32(%rax), %xmm4   // p_i
    subsd   %xmm1, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    divsd   %xmm0, %xmm4      // xmm4 = Z

    // a = max(0, min(1, (0.85 - b) / 0.10))
    movsd   .Lc85(%rip), %xmm0
    subsd   %xmm2, %xmm0      // 0.85 - b
    divsd   .Lc10(%rip), %xmm0
    xorps   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lc1(%rip), %xmm1
    minsd   %xmm1, %xmm0      // a

    // Check u_i < u_{i-2}
    movq    8(%r13), %rax
    movsd   8(%rax), %xmm2    // u_{i-2}
    movq    24(%r13), %rax
    movsd   8(%rax), %xmm3    // u_i
    ucomisd %xmm2, %xmm3
    jnb     .Lf_equal1        // if u_i >= u_{i-2}, f=1

    // compute (0.75 - Z) / 0.50
    movsd   .Lc75(%rip), %xmm2
    subsd   %xmm4, %xmm2
    divsd   .Lc50(%rip), %xmm2
    xorps   %xmm3, %xmm3
    maxsd   %xmm3, %xmm2
    movsd   .Lc1(%rip), %xmm3
    minsd   %xmm3, %xmm2      // min(1, ...)
    maxsd   %xmm0, %xmm2      // max(a, ...) -> f
    jmp     .Lstore_f1

.Lf_equal1:
    movsd   .Lc1(%rip), %xmm2
.Lstore_f1:
    movsd   %xmm2, -48(%rbp)  // save f_{i-1}

    // ========== Compute f_i (j = i) ==========
    // Need cells offsets 1,2,3,4,5
    // Delta p = |p_{i+1} - p_{i-1}|
    movq    16(%r13), %rax
    movsd   32(%rax), %xmm0   // p_{i-1}
    movq    32(%r13), %rax
    movsd   32(%rax), %xmm1   // p_{i+1}
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1
    movapd  %xmm1, %xmm2      // Delta p

    // b = Delta / max(eta, |p_{i+2} - p_{i-2}|)
    movq    8(%r13), %rax
    movsd   32(%rax), %xmm0   // p_{i-2}
    movq    40(%r13), %rax
    movsd   32(%rax), %xmm3   // p_{i+2}
    subsd   %xmm0, %xmm3
    andpd   .Labsmask(%rip), %xmm3
    movsd   .Leta(%rip), %xmm0
    maxsd   %xmm3, %xmm0
    divsd   %xmm0, %xmm2      // xmm2 = b

    // Z = Delta / (gamma_i * p_i)
    movq    24(%r13), %rax
    movsd   40(%rax), %xmm0   // gamma_i
    movsd   32(%rax), %xmm1   // p_i
    mulsd   %xmm1, %xmm0
    // reload Delta
    movq    16(%r13), %rax
    movsd   32(%rax), %xmm1
    movq    32(%r13), %rax
    movsd   32(%rax), %xmm4
    subsd   %xmm1, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    divsd   %xmm0, %xmm4      // Z

    // a
    movsd   .Lc85(%rip), %xmm0
    subsd   %xmm2, %xmm0
    divsd   .Lc10(%rip), %xmm0
    xorps   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lc1(%rip), %xmm1
    minsd   %xmm1, %xmm0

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
    movsd   %xmm2, -56(%rbp)  // save f_i

    // ========== Compute f_{i+1} (j = i+1) ==========
    // Need cells offsets 2,3,4,5,6
    // Delta p = |p_{i+2} - p_i|
    movq    24(%r13), %rax
    movsd   32(%rax), %xmm0   // p_i
    movq    40(%r13), %rax
    movsd   32(%rax), %xmm1   // p_{i+2}
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1
    movapd  %xmm1, %xmm2

    // b = Delta / max(eta, |p_{i+3} - p_{i-1}|)
    movq    16(%r13), %rax
    movsd   32(%rax), %xmm0   // p_{i-1}
    movq    48(%r13), %rax
    movsd   32(%rax), %xmm3   // p_{i+3}
    subsd   %xmm0, %xmm3
    andpd   .Labsmask(%rip), %xmm3
    movsd   .Leta(%rip), %xmm0
    maxsd   %xmm3, %xmm0
    divsd   %xmm0, %xmm2

    // Z = Delta / (gamma_{i+1} * p_{i+1})
    movq    32(%r13), %rax
    movsd   40(%rax), %xmm0   // gamma
    movsd   32(%rax), %xmm1   // p
    mulsd   %xmm1, %xmm0
    movq    24(%r13), %rax
    movsd   32(%rax), %xmm1
    movq    40(%r13), %rax
    movsd   32(%rax), %xmm4
    subsd   %xmm1, %xmm4
    andpd   .Labsmask(%rip), %xmm4
    divsd   %xmm0, %xmm4

    // a
    movsd   .Lc85(%rip), %xmm0
    subsd   %xmm2, %xmm0
    divsd   .Lc10(%rip), %xmm0
    xorps   %xmm1, %xmm1
    maxsd   %xmm1, %xmm0
    movsd   .Lc1(%rip), %xmm1
    minsd   %xmm1, %xmm0

    // Check u_{i+2} < u_i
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

    // flat[i] = min(f_{i-1}, f_i, f_{i+1})
    movsd   -48(%rbp), %xmm0
    minsd   -56(%rbp), %xmm0
    minsd   %xmm2, %xmm0

    // store to flat[i]
    movq    %r10, %rax
    imulq   $8, %r11, %rcx
    addq    %rcx, %rax
    movsd   %xmm0, (%rax)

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
