    .text
    .globl spark_flattening
    .type spark_flattening, @function

// void spark_flattening(long n, const double *q, double *flat)
// rdi = n, rsi = q, rdx = flat
spark_flattening:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movq    %rsi, %r15             // q
    movq    %rdx, %rbx             // flat
    xorl    %r14d, %r14d           // i = 0

    // Load constants
    movsd   .Lc85(%rip), %xmm14    // 0.85
    movsd   .Lc75(%rip), %xmm15    // 0.75
    movsd   .Lc01(%rip), %xmm13    // 0.1
    movsd   .Lc05(%rip), %xmm12    // 0.5
    movsd   .Lzero(%rip), %xmm11   // 0.0
    movsd   .Lone(%rip), %xmm10    // 1.0
    movsd   .Leps(%rip), %xmm9     // 1e-99

.Lloop_i:
    cmpq    %rdi, %r14
    jge     .Ldone

    // min = 1.0
    movapd  %xmm10, %xmm8

    // j = i-1
    movq    %r14, %rax
    decq    %rax
    call    .Lcompute_for_j
    minsd   %xmm0, %xmm8

    // j = i
    movq    %r14, %rax
    call    .Lcompute_for_j
    minsd   %xmm0, %xmm8

    // j = i+1
    movq    %r14, %rax
    incq    %rax
    call    .Lcompute_for_j
    minsd   %xmm0, %xmm8

    // store flat[i]
    movsd   %xmm8, (%rbx,%r14,8)
    incq    %r14
    jmp     .Lloop_i

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

// Compute flattening value for given j in rax.
// Returns value in xmm0.
// Uses r15 = q.
// Clobbers xmm0-xmm7.
.Lcompute_for_j:
    // base = q + 7*(j+3)*8 = q + 56*j + 168
    leaq    168(%r15), %rcx
    imulq   $56, %rax, %rax
    addq    %rax, %rcx             // pointer to cell j

    // d = |p_{j+1} - p_{j-1}|
    movsd   -56+32(%rcx), %xmm0    // p_{j-1}  (offset -7*8+4*8 = -24)
    movsd   56+32(%rcx), %xmm1     // p_{j+1}  (offset +7*8+4*8 = +88)
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1

    // denom_beta = |p_{j+2} - p_{j-2}|
    movsd   -112+32(%rcx), %xmm2   // p_{j-2}  (offset -14*8+4*8 = -80)
    movsd   112+32(%rcx), %xmm3    // p_{j+2}  (offset +14*8+4*8 = +144)
    subsd   %xmm2, %xmm3
    andpd   .Labsmask(%rip), %xmm3
    maxsd   %xmm9, %xmm3           // max with 1e-99
    movapd  %xmm1, %xmm4
    divsd   %xmm3, %xmm4           // beta

    // z = d / (gamma_j * p_j)
    movsd   40(%rcx), %xmm5        // gamma (offset 5*8 = 40)
    movsd   32(%rcx), %xmm6        // p_j   (offset 4*8 = 32)
    mulsd   %xmm6, %xmm5
    maxsd   %xmm9, %xmm5           // avoid div by zero
    movapd  %xmm1, %xmm3
    divsd   %xmm5, %xmm3           // z

    // velocity condition: v_{j+1} < v_{j-1} ?
    movsd   -56+8(%rcx), %xmm6     // v_{j-1}  (offset -7*8+1*8 = -48)
    movsd   56+8(%rcx), %xmm7      // v_{j+1}  (offset +7*8+1*8 = +64)
    ucomisd %xmm6, %xmm7
    jae     .Lset_one

    // compute (0.85 - beta) / 0.1
    movapd  %xmm14, %xmm0
    subsd   %xmm4, %xmm0
    divsd   %xmm13, %xmm0
    maxsd   %xmm11, %xmm0
    minsd   %xmm10, %xmm0

    // compute (0.75 - z) / 0.5
    movapd  %xmm15, %xmm1
    subsd   %xmm3, %xmm1
    divsd   %xmm12, %xmm1
    maxsd   %xmm11, %xmm1
    minsd   %xmm10, %xmm1

    // take the larger of the two
    maxsd   %xmm1, %xmm0
    ret

.Lset_one:
    movsd   %xmm10, %xmm0
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
.Labsmask:
    .quad 0x7fffffffffffffff
.Leps:
    .double 1e-99
.Lc85:
    .double 0.85
.Lc75:
    .double 0.75
.Lc01:
    .double 0.1
.Lc05:
    .double 0.5
.Lzero:
    .double 0.0
.Lone:
    .double 1.0

    .section .note.GNU-stack,"",@progbits
