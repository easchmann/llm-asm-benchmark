/* void spark_flattening(long n, const double *q, double *flat)
 *
 * rdi = n
 * rsi = q
 * rdx = flat
 *
 * Cell layout: 7 doubles per cell, index i stored at q[7*(i+3)]
 * value(i, v) = q[7*(i+3) + v]
 *   v=0 density, v=1 xvel, v=2 yvel, v=3 zvel, v=4 pressure, v=5 gamma, v=6 ie
 *
 * For each j, compute val(j):
 *   d = |p(j+1) - p(j-1)|
 *   denom = |p(j+2) - p(j-2)|  (clamped to >= 1e-99)
 *   beta = d / denom
 *   z = d / (gamma(j) * p(j))
 *   if xvel(j+1) < xvel(j-1):
 *       a = (0.85 - beta) / 0.10   clamp [0,1]
 *       b = (0.75 - z) / 0.50      cap at 1
 *       val = max(a, b)
 *   else:
 *       val = 1
 *
 * flat[i] = min(val(i-1), val(i), val(i+1))
 */

.text
.globl spark_flattening
.type spark_flattening,@function

spark_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15      /* n */
    movq    %rsi, %r14      /* q */
    movq    %rdx, %r13      /* flat */

    xorq    %rbx, %rbx      /* i = 0 */

.Lloop_i:
    leaq    -1(%rbx), %r8
    call    val_j
    movsd   %xmm0, %xmm8

    movq    %rbx, %r8
    call    val_j
    movsd   %xmm0, %xmm9

    leaq    1(%rbx), %r8
    call    val_j
    movsd   %xmm0, %xmm10

    minsd   %xmm9, %xmm8
    minsd   %xmm10, %xmm8

    movsd   %xmm8, (%r13, %rbx, 8)

    incq    %rbx
    cmpq    %r15, %rbx
    jl      .Lloop_i

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %rbx
.Ldone:
    ret

/* -----------------------------------------------------------------
 * val_j: compute val(j) given j in r8 (signed index)
 * uses r14 = q base pointer
 * returns result in xmm0
 * clobbers: rax, rcx, xmm0-xmm7, xmm11-xmm15
 * ----------------------------------------------------------------- */
val_j:
    leaq    4(%r8), %rax
    imulq   $56, %rax, %rcx
    addq    %r14, %rcx
    movsd   32(%rcx), %xmm0     /* p(j+1) */

    leaq    2(%r8), %rax
    imulq   $56, %rax, %rcx
    addq    %r14, %rcx
    movsd   32(%rcx), %xmm1     /* p(j-1) */

    movapd  %xmm0, %xmm2
    subsd   %xmm1, %xmm2
    movabsq $0x7FFFFFFFFFFFFFFF, %rax
    movq    %rax, %xmm3
    andpd   %xmm3, %xmm2        /* xmm2 = d = |p(j+1)-p(j-1)| */

    leaq    4(%r8), %rax
    imulq   $56, %rax, %rcx
    addq    %r14, %rcx
    movsd   8(%rcx), %xmm4      /* xvel(j+1) */

    leaq    2(%r8), %rax
    imulq   $56, %rax, %rcx
    addq    %r14, %rcx
    movsd   8(%rcx), %xmm5      /* xvel(j-1) */

    comisd  %xmm5, %xmm4
    jae     .Lelse_one          /* if xvel(j+1) >= xvel(j-1), val = 1 */

    leaq    5(%r8), %rax
    imulq   $56, %rax, %rcx
    addq    %r14, %rcx
    movsd   32(%rcx), %xmm6     /* p(j+2) */

    leaq    1(%r8), %rax
    imulq   $56, %rax, %rcx
    addq    %r14, %rcx
    movsd   32(%rcx), %xmm7     /* p(j-2) */

    movapd  %xmm6, %xmm11
    subsd   %xmm7, %xmm11
    andpd   %xmm3, %xmm11       /* xmm11 = |p(j+2)-p(j-2)| pre-clamp */

    leaq    .Lc_1e99(%rip), %rax
    movsd   (%rax), %xmm12
    maxsd   %xmm12, %xmm11      /* xmm11 = denom clamped */

    movapd  %xmm2, %xmm13
    divsd   %xmm11, %xmm13      /* xmm13 = beta */

    leaq    3(%r8), %rax
    imulq   $56, %rax, %rcx
    addq    %r14, %rcx
    movsd   32(%rcx), %xmm14    /* p(j) */
    movsd   40(%rcx), %xmm15    /* gamma(j) */
    mulsd   %xmm14, %xmm15      /* gamma*p(j) */
    movapd  %xmm2, %xmm0
    divsd   %xmm15, %xmm0       /* xmm0 = z */

    leaq    .Lc_085(%rip), %rax
    movsd   (%rax), %xmm1
    subsd   %xmm13, %xmm1       /* 0.85 - beta */
    leaq    .Lc_010(%rip), %rax
    divsd   (%rax), %xmm1       /* a (unclamped) */
    xorpd   %xmm4, %xmm4
    maxsd   %xmm4, %xmm1
    leaq    .Lc_1(%rip), %rax
    movsd   (%rax), %xmm5
    minsd   %xmm5, %xmm1        /* xmm1 = a clamped [0,1] */

    leaq    .Lc_075(%rip), %rax
    movsd   (%rax), %xmm6
    subsd   %xmm0, %xmm6        /* 0.75 - z */
    leaq    .Lc_050(%rip), %rax
    divsd   (%rax), %xmm6       /* b (unclamped) */
    minsd   %xmm5, %xmm6        /* cap at 1 only */

    maxsd   %xmm6, %xmm1        /* val = max(a, b) */
    movapd  %xmm1, %xmm0
    ret

.Lelse_one:
    leaq    .Lc_1(%rip), %rax
    movsd   (%rax), %xmm0
    ret

.section .rodata
.align 8
.Lc_1e99:
    .double 1e-99
.Lc_085:
    .double 0.85
.Lc_010:
    .double 0.10
.Lc_075:
    .double 0.75
.Lc_050:
    .double 0.50
.Lc_1:
    .double 1.0
