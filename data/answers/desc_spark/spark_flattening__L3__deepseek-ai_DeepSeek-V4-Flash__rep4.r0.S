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
    subq    $8, %rsp               // align stack

    // special case: n == 1 (index i=0 only)
    cmpq    $1, %rdi
    jne     .Lgeneral

    // i=0: cells -1,0,1
    // cell -1 (j=-1): q[7*2+0..6]  -> actually q base: cell k is q+7*(k+3)
    // We'll compute directly.
    leaq    (%rsi), %rax           // q base
    // j = -1: cells -2,-1,0,1,2
    // d = |p(-1+1) - p(-1-1)| = |p0 - p-2|
    // p-2 = q[7*1+4], p0 = q[7*3+4]
    movsd   7*1*8+4*8(%rsi), %xmm0 // p-2
    movsd   7*3*8+4*8(%rsi), %xmm1 // p0
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1 // abs
    // d stored in xmm1
    // denom_beta = |p(-1+2) - p(-1-2)| = |p1 - p-3|
    movsd   7*0*8+4*8(%rsi), %xmm2 // p-3
    movsd   7*4*8+4*8(%rsi), %xmm3 // p1
    subsd   %xmm2, %xmm3
    andpd   .Labsmask(%rip), %xmm3 // denom_beta
    // clamp denom to >= 1e-99
    movsd   .Leps(%rip), %xmm4
    maxsd   %xmm4, %xmm3
    // beta = d / denom
    divsd   %xmm3, %xmm1           // beta
    // z = d / (gamma_j * p_j) for j=-1 --> gamma = q[7*2+5], p = q[7*2+4]
    movsd   7*2*8+5*8(%rsi), %xmm5 // gamma
    movsd   7*2*8+4*8(%rsi), %xmm6 // p
    mulsd   %xmm6, %xmm5           // gamma*p
    movsd   .Leps(%rip), %xmm4
    maxsd   %xmm4, %xmm5           // avoid div by zero
    movapd  %xmm1, %xmm7           // save beta for later
    divsd   %xmm5, %xmm1           // z
    // check velocity condition: v0 < v-2 ?
    movsd   7*3*8+1*8(%rsi), %xmm2 // v0
    movsd   7*1*8+1*8(%rsi), %xmm3 // v-2
    ucomisd %xmm3, %xmm2
    jae     .Lcell0_other

    // compute two: (0.85-beta)/0.1, (0.75-z)/0.5
    movapd  %xmm7, %xmm1           // beta
    movsd   .Lc85(%rip), %xmm0
    subsd   %xmm1, %xmm0
    divsd   .Lc01(%rip), %xmm0
    // clamp to [0,1]
    maxsd   .Lzero(%rip), %xmm0
    minsd   .Lone(%rip), %xmm0
    // second
    movsd   .Lc75(%rip), %xmm1
    subsd   %xmm1, %xmm1
    subsd   %xmm1, %xmm1           // just clear, we'll redo
    movsd   .Lc75(%rip), %xmm1
    subsd   %xmm7? Actually z is in xmm1? Let's fix.
    // We'll recompute z from saved beta? We have z in xmm1? We overwrote.
    // Better store d, beta, z in registers.
    // This path is messy; we'll restructure to use stack for j values.
    // For simplicity, we'll jump to a helper that computes for given j.
    // But n==1 special case we can just compute directly with a loop over j.
    jmp     .Ldo_j_loop

    .align 16
.Lcell0_other:
    // value = 1.0 for this j
    movsd   .Lone(%rip), %xmm0
    jmp     .Lstore_j

.Ldo_j_loop:
    // We'll handle by computing j = -1,0,1 in a loop.
    // For clarity, we'll jump to general loop for n=1.
    // n==1 case can use general routine by pretending n=1.
    // Easier: just set n=1 and call general loop below.
    // So we'll skip special case entirely.

.Lgeneral:
    // We'll compute flat[i] for i=0..n-1.
    // For each i, loop over j = i-1,i,i+1, take min.

    xorl    %r14d, %r14d           // i = 0
    // We'll load constants once
    movsd   .Lc85(%rip), %xmm14    // 0.85
    movsd   .Lc75(%rip), %xmm15    // 0.75
    movsd   .Lc01(%rip), %xmm13    // 0.1
    movsd   .Lc05(%rip), %xmm12    // 0.5
    movsd   .Lzero(%rip), %xmm11   // 0.0
    movsd   .Lone(%rip), %xmm10    // 1.0
    movsd   .Leps(%rip), %xmm9     // 1e-99

    // Save q base and flat base
    movq    %rsi, %r15
    movq    %rdx, %rbx

.Lloop_i:
    cmpq    %rdi, %r14
    jge     .Ldone

    // We'll compute for j = i-1, i, i+1
    movsd   .Lone(%rip), %xmm0     // min = 1.0
    // j = i-1
    movq    %r14, %rax
    decq    %rax                   // j
    // compute for j
    call    .Lcompute_for_j
    // min
    minsd   %xmm0, %xmm0           // keep min (xmm0 already min)
    // actually we need to update min: min = min(min, val)
    // We'll store min in xmm8
    movapd  %xmm0, %xmm8           // initial min

    // j = i
    movq    %r14, %rax
    call    .Lcompute_for_j
    minsd   %xmm8, %xmm0
    movapd  %xmm0, %xmm8

    // j = i+1
    movq    %r14, %rax
    incq    %rax
    call    .Lcompute_for_j
    minsd   %xmm8, %xmm0

    // store result
    movsd   %xmm0, (%rbx,%r14,8)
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
// Uses r15 = q, r14 = i, rbx = flat (not used here).
// Clobbers xmm0-xmm7.
.Lcompute_for_j:
    // j in rax
    // Check bounds? We assume j is in [-1, n] because i in [0,n-1]
    // For j = -1 or j = n, cells j-2..j+2 still exist (guard cells).
    // So we don't need bounds check.

    // Compute base index: q + 7*(j+3)
    // reg = rax (j)
    leaq    7*8(%r15), %rcx        // base = q + 56
    imulq   $56, %rax, %rax        // j*56
    addq    %rax, %rcx             // points to cell j (offset 7*(j+3)*8)

    // Load p_{j-1}, p_{j+1}, p_{j-2}, p_{j+2}, gamma_j, p_j, v_{j-1}, v_{j+1}
    // p_{j-1} = (rcx - 7*8)[4]
    // p_{j+1} = (rcx + 7*8)[4]
    // p_{j-2} = (rcx - 14*8)[4]
    // p_{j+2} = (rcx + 14*8)[4]
    // gamma_j = rcx[5]
    // p_j     = rcx[4]
    // v_{j-1} = (rcx - 7*8)[1]
    // v_{j+1} = (rcx + 7*8)[1]

    // d = |p_{j+1} - p_{j-1}|
    movsd   -7*8+4*8(%rcx), %xmm0  // p_{j-1}
    movsd   7*8+4*8(%rcx), %xmm1   // p_{j+1}
    subsd   %xmm0, %xmm1
    andpd   .Labsmask(%rip), %xmm1 // d

    // denom_beta = |p_{j+2} - p_{j-2}|
    movsd   -14*8+4*8(%rcx), %xmm2 // p_{j-2}
    movsd   14*8+4*8(%rcx), %xmm3  // p_{j+2}
    subsd   %xmm2, %xmm3
    andpd   .Labsmask(%rip), %xmm3
    maxsd   %xmm9, %xmm3           // max with eps
    // beta = d / denom
    movapd  %xmm1, %xmm4
    divsd   %xmm3, %xmm4           // beta

    // z = d / (gamma_j * p_j)
    movsd   5*8(%rcx), %xmm5       // gamma
    movsd   4*8(%rcx), %xmm6       // p_j
    mulsd   %xmm6, %xmm5
    maxsd   %xmm9, %xmm5           // avoid div by zero
    movapd  %xmm1, %xmm3           // d
    divsd   %xmm5, %xmm3           // z

    // velocity condition: v_{j+1} < v_{j-1} ?
    movsd   -7*8+1*8(%rcx), %xmm6  // v_{j-1}
    movsd   7*8+1*8(%rcx), %xmm7   // v_{j+1}
    ucomisd %xmm6, %xmm7
    jae     .Lset_one

    // compute (0.85-beta)/0.1
    movapd  %xmm14, %xmm0
    subsd   %xmm4, %xmm0
    divsd   %xmm13, %xmm0
    maxsd   %xmm11, %xmm0
    minsd   %xmm10, %xmm0

    // compute (0.75-z)/0.5
    movapd  %xmm15, %xmm1
    subsd   %xmm3, %xmm1
    divsd   %xmm12, %xmm1
    // cap at 1 (min with 1, but also >=0)
    maxsd   %xmm11, %xmm1
    minsd   %xmm10, %xmm1

    // take larger of the two
    maxsd   %xmm1, %xmm0
    ret

.Lset_one:
    movsd   %xmm10, %xmm0
    ret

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

    .size spark_flattening, .-spark_flattening
    .section .note.GNU-stack,"",@progbits
