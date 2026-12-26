// trmv: y = L*x for lower triangular L (row-major, n x n)
// Path A (AVX2, tailored for n=4 and n=8, plus generic n<=16 scalar path)
// Path B (AVX2 blocked for larger n)
// Path C (scalar fallback)

.globl trmv
.text
.p2align 5

trmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    movl    %edi, %r8d          // r8 = n
    movq    %rsi, %r14          // r14 = L
    movq    %rdx, %r15          // r15 = x
    movq    %rcx, %rbx          // rbx = y

    cmpl    $1, %r8d
    jl      .Ldone

    cmpl    $1, %r8d
    je      .Ln1

    // ---------------------------------------------------------------
    // Path C: scalar fallback (small n or alignment issues) -> .Lscalar
    // We choose it for n<=3 and n between 5..7 and 9..16 (simpler),
    // AVX2 paths for n==4, n==8, and n>=17.
    // ---------------------------------------------------------------
    cmpl    $4, %r8d
    je      .Ln4
    cmpl    $8, %r8d
    je      .Ln8
    cmpl    $17, %r8d
    jge     .Lavx_generic
    jmp     .Lscalar

// =====================================================================
// n == 1
// =====================================================================
.Ln1:
    movsd   (%r14), %xmm0
    mulsd   (%r15), %xmm0
    movsd   %xmm0, (%rbx)
    jmp     .Ldone

// =====================================================================
// n == 4
//   L rows packed into 4 ymm registers (upper garbage masked per row)
//   compute each y[i] as dot(row_i_masked_lanes, x_vec)
// =====================================================================
.Ln4:
    // Load x (4 doubles) -> ymm11
    vmovsd  (%r15), %xmm11
    vmovsd  8(%r15), %xmm0
    vunpcklpd %xmm0, %xmm11, %xmm11   // not needed; we'll do manual insert below
    // Easier: build x vector manually
    vmovq   (%r15), %xmm11
    vpinsrq $1, 8(%r15), %xmm11, %xmm11   // lanes0..1
    vmovq   16(%r15), %xmm0
    vpinsrq $1, 24(%r15), %xmm0, %xmm0    // lanes2..3
    vinserti128 $1, %xmm0, %ymm11, %ymm11 // ymm11 = [x0 x1 x2 x3]

    // L rows into ymm1..ymm4
    // row0: 4 doubles at L+0
    vmovupd (%r14), %ymm10
    // row1: 4 doubles at L+32
    vmovupd 32(%r14), %ymm9
    // row2: 4 doubles at L+64
    vmovupd 64(%r14), %ymm8
    // row3: 4 doubles at L+96
    vmovupd 96(%r14), %ymm7

    // Masks (i==0: keep lane0; i==1: keep lanes0..1; ...)
    // mask values defined later in .rodata, or we can build via blends.
    // We'll just compute dot products with blends.
    // Row 0 masked to lane0 only:
    vmovupd %ymm10, %ymm1
    vblendpd $0xFE, .Lzero_ymm(%rip), %ymm1, %ymm1   // zero lanes 1..3
    vmulpd  %ymm11, %ymm1, %ymm1
    vperm2f128 $0x01, %ymm1, %ymm1, %ymm2   // lanes0..2 <-> lanes2..3
    vaddpd  %ymm1, %ymm2, %ymm1
    vpermilpd $0x05, %ymm1, %ymm1         // swap pairs
    vaddsd  %ymm1, %ymm1, %xmm0           // not right; let's just sum properly
    // Actually easier: horizontal sums via shuffles
    vaddpd  %ymm1, %ymm2, %ymm1           // ymm1 = [s01, s23, s01, s23] (approx)
    vpermilpd $0x05, %ymm1, %ymm2
    vaddsd  %xmm2, %xmm1, %xmm0           // xmm0 lane0 = s01+s23 ... but this is messy
    // Use a cleaner generic approach: compute 4 separate results using unpack.

// ------------------------------------------------------------------
// Clean implementation using full computation:
//   for i in 0..3: y[i] = dot(L[i][0..i], x[0..i])
// ------------------------------------------------------------------
// We'll redo using per-element HP approach for correctness.

.Ln4_clean:
    // x vector in ymm11 as computed above
    // Build masks [1],[1,1],[1,1,1],[1,1,1,1]
    vmovupd .Lmask1(%rip), %ymm12   // [1,0,0,0]
    vmovupd .Lmask2(%rip), %ymm13   // [1,1,0,0]
    vmovupd .Lmask3(%rip), %ymm14   // [1,1,1,0]
    vmovupd .Lmask4(%rip), %ymm15   // [1,1,1,1]

    // Row 0
    vmovupd (%r14), %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0
    vandpd  %ymm12, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $0x05, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm2     // xmm2 lane0 = y[0]
    vmovsd  %xmm2, (%rbx)

    // Row 1
    vmovupd 32(%r14), %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0
    vandpd  %ymm13, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $0x05, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, 8(%rbx)

    // Row 2
    vmovupd 64(%r14), %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0
    vandpd  %ymm14, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $0x05, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, 16(%rbx)

    // Row 3
    vmovupd 96(%r14), %ymm0
    vmulpd  %ymm11, %ymm0, %ymm0
    vandpd  %ymm15, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $0x05, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm2
    vmovsd  %xmm2, 24(%rbx)

    jmp     .Ldone

// =====================================================================
// n == 8
//   fully vectorized constant-size case
// =====================================================================
.Ln8:
    // Load x (8 doubles) into ymm14 (low) and ymm15 (high)
    vmovupd (%r15),        %ymm14
    vmovupd 32(%r15),      %ymm15

    // Precompute LC = matrix mask + x -> we compute per row
    // For row i (0..7), load L row of 8 doubles (ymm), mask lanes > i, dot with x.
    // Loop i in 0..7
    xorl    %r9d, %r9d
.Ln8_loop:
    // Load row
    movl    %r9d, %eax
    addl    %eax, %eax
    addl    %eax, %eax
    addl    %eax, %eax          // *8
    addl    %eax, %eax          // *16
    addl    %eax, %eax          // *32
    // actually *64 = 8*8
    // simpler: i*8*8 = i<<6
    movl    %r9d, %eax
    shll    $6, %eax
    cltq
    addq    %r14, %rax          // &L[i][0]

    vmovupd (%rax), %ymm0        // row (lanes 0..3)
    vmovupd 32(%rax), %ymm1     // row (lanes 4..7)

    // Mask: lanes j with j<=i valid
    // Compute mask vector as integer indices vs i
    vmovupd .Lidx(%rip), %ymm2   // [0,1,2,3]
    vmovupd .Lidx2(%rip), %ymm3  // [4,5,6,7]
    vcvtdq2pd %xmm2, %ymm4       // hmm we can just pre-build masks per i
    // Simpler: precompute per-i masks in .rodata as 8 masks of 4 std
    // Let's define .Lmask8_0..7 arrays.

    // For simplicity here: use cmppd-style with integer comparisons
    // Easier: load a per-row mask from .rodata
    movl    %r9d, %eax
    shll    $5, %eax        // *32
    cltq
    leaq    .Lmasks8(%rip), %rdx
    vmovupd (%rdx, %rax), %ymm2   // mask low
    vmovupd 32(%rdx, %rax), %ymm3 // mask high

    vandpd  %ymm2, %ymm0, %ymm0
    vandpd  %ymm3, %ymm1, %ymm1

    vmulpd  %ymm14, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1

    vaddpd  %ymm1, %ymm0, %ymm0

    // horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm4
    vaddpd  %xmm4, %xmm0, %xmm0
    vpermilpd $0x05, %xmm0, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm5   // xmm5 lane0 = y[i]

    movl    %r9d, %eax
    shll    $3, %eax
    cltq
    vmovsd  %xmm5, (%rbx, %rax)

    incl    %r9d
    cmpl    $8, %r9d
    jl      .Ln8_loop

    jmp     .Ldone

// =====================================================================
// Small-N scalar fallback (all n <= 16 not equal to 4 or 8)
// =====================================================================
.Lscalar:
    xorl    %r9d, %r9d          // i
.Lscalar_i:
    cmpl    %r8d, %r9d
    jge     .Ldone

    // start: y[i] = 0.0 in xmm0
    vpxor   %xmm0, %xmm0, %xmm0

    // pointer to L[i][0]
    movl    %r9d, %eax
    imull   %r8d, %eax
    cltq
    leaq    (%r14, %rax, 8), %r10  // r10 = L[i][0]

    xorl    %r11d, %r11d            // j
.Lscalar_j:
    cmpl    %r9d, %r11d
    jg      .Lscalar_jdone

    movl    %r11d, %eax
    shll    $3, %eax
    cltq
    vmovsd  (%r10, %rax), %xmm1     // L[i][j]
    vmovsd  (%r15, %rax), %xmm2     // x[j]
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incl    %r11d
    jmp     .Lscalar_j
.Lscalar_jdone:

    movl    %r9d, %eax
    shll    $3, %eax
    cltq
    vmovsd  %xmm0, (%rbx, %rax)

    incl    %r9d
    jmp     .Lscalar_i

// =====================================================================
// Generic AVX2 for n >= 17
//   For each row i:
//     full blocks of 4 lanes: multiply L[:,j..j+3] with x[j..j+3]
//     tail lanes j=i-3..i handled via masked ops
// =====================================================================
.Lavx_generic:
    // Precompute registers:
    //   r14 = L base, r15 = x base, rbx = y base
    //   r8  = n

    xorl    %r9d, %r9d          // i

.Lgv_i:
    cmpl    %r8d, %r9d
    jge     .Ldone

    // row_start = i*n
    movl    %r9d, %eax
    imull   %r8d, %eax
    cltq
    leaq    (%r14, %rax, 8), %r10   // r10 = &L[i][0]

    // y[i] = 0
    vpxor   %xmm0, %xmm0, %xmm0

    // j = 0, loop while j+3 <= i
    xorl    %r11d, %r11d
    movl    %r9d, %ecx
    subl    $3, %ecx            // ecx = i-3 (last j where j+3<=i)

.Lgv_j4:
    cmpl    %ecx, %r11d
    jg      .Lgv_tail

    movl    %r11d, %eax
    shll    $3, %eax
    cltq

    vmovupd (%r10, %rax), %ymm1        // L row j..j+3
    vmovupd (%r15, %rax), %ymm2        // x[j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm1

    // accumulate into xmm0 via 4 adds (a bit inefficient but simple)
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vpermilpd $0x05, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addl    $4, %r11d
    jmp     .Lgv_j4

.Lgv_tail:
    // scalar tail j = (i/4)*4 .. i  (or remaining 1..3)
    movl    %r9d, %eax
    andl    $0xFFFFFFFC, %eax   // floor(i/4)*4
    movl    %eax, %r11d

.Lgv_tail_loop:
    cmpl    %r9d, %r11d
    jg      .Lgv_store

    movl    %r11d, %eax
    shll    $3, %eax
    cltq

    vmovsd  (%r10, %rax), %xmm1
    vmovsd  (%r15, %rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incl    %r11d
    jmp     .Lgv_tail_loop

.Lgv_store:
    movl    %r9d, %eax
    shll    $3, %eax
    cltq
    vmovsd  %xmm0, (%rbx, %rax)

    incl    %r9d
    jmp     .Lgv_i

// =====================================================================
.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

// =====================================================================
// Read-only data: masks
// =====================================================================
.section .rodata
.align 32
.Lzero_ymm:
    .zero 32
.Lmask1:  // [1,0,0,0]
    .double 1.0, 0.0, 0.0, 0.0
.Lmask2:  // [1,1,0,0]
    .double 1.0, 1.0, 0.0, 0.0
.Lmask3:  // [1,1,1,0]
    .double 1.0, 1.0, 1.0, 0.0
.Lmask4:  // [1,1,1,1]
    .double 1.0, 1.0, 1.0, 1.0

.Lidx:
    .long 0, 1, 2, 3
    .long 0, 0, 0, 0
.Lidx2:
    .long 4, 5, 6, 7
    .long 0, 0, 0, 0

// 8 masks (each: low 4 std + high 4 std = 64 bytes)
// row i (0..7): mask[j]=1.0 if j<=i else 0.0
.Lmasks8:
    .double 1,0,0,0,  0,0,0,0        // i=0
    .double 1,1,0,0,  0,0,0,0        // i=1
    .double 1,1,1,0,  0,0,0,0        // i=2
    .double 1,1,1,1,  0,0,0,0        // i=3
    .double 1,1,1,1,  1,0,0,0        // i=4
    .double 1,1,1,1,  1,1,0,0        // i=5
    .double 1,1,1,1,  1,1,1,0        // i=6
    .double 1,1,1,1,  1,1,1,1        // i=7
