/*
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * Computes the flattening coefficient flat[i] for i = 0 .. n-1.
 * q holds cells -3 .. n+2, 7 doubles per cell:
 *   q[7*(j+3)+0] density, +1 x-vel, +2 y-vel, +3 z-vel,
 *   +4 pressure, +5 gamma, +6 internal energy.
 *
 * For each j, cell base pointer b = q + 7*(j+3):
 *   p_j     = b[ 4]      p_{j-1} = b[-3]      p_{j-2} = b[-10]
 *   p_{j+1} = b[11]      p_{j+2} = b[18]
 *   gamma_j = b[ 5]      u_{j-1} = b[-6]      u_{j+1} = b[ 8]
 *
 * eps = |p_{j+1}-p_{j-1}|
 * b_j = eps / max(1e-99, |p_{j+2}-p_{j-2}|)
 * Z_j = eps / (gamma_j * p_j)
 * a_j = max(0, min(1, (0.85 - b_j)/0.1))
 * f_j = max(a_j, min(1, (0.75 - Z_j)/0.5))  if u_{j+1} < u_{j-1} else 1
 * flat[i] = min(f_{i-1}, f_i, f_{i+1})
 *
 * Implemented with a sliding window: f_j is computed for j = -1 .. n+1,
 * f_{j-2}/f_{j-1}/f_j kept in xmm14/xmm15/xmm13; flat[j-1] is emitted once f_j
 * is done. Only SSE2 scalar double instructions are used.
 */

    .text
    .p2align 4

/* COMPUTE_F base : compute f_j, cell base address in \base, result in %xmm13 */
.macro COMPUTE_F base
    movsd   -10(\base), %xmm0                  /* p_{j-2} */
    movsd   18(\base), %xmm1                   /* p_{j+2} */
    movsd   11(\base), %xmm2                   /* p_{j+1} */
    movsd   -3(\base), %xmm3                   /* p_{j-1} */
    movapd  %xmm2, %xmm4
    subsd   %xmm3, %xmm4                       /* p_{j+1} - p_{j-1} */
    andpd   %xmm9, %xmm4                       /* eps = |...| */
    movapd  %xmm1, %xmm5
    subsd   %xmm0, %xmm5                       /* p_{j+2} - p_{j-2} */
    andpd   %xmm9, %xmm5                       /* |...| */
    maxsd   ETAC(%rip), %xmm5                  /* max(eta, |...|) */
    movapd  %xmm4, %xmm6
    divsd   %xmm5, %xmm6                       /* b_j */
    movsd   C085(%rip), %xmm7                  /* 0.85 */
    subsd   %xmm6, %xmm7                       /* 0.85 - b_j */
    divsd   C010(%rip), %xmm7                  /* / 0.1 */
    minsd   C1(%rip), %xmm7                    /* min(1, ...) */
    xorpd   %xmm8, %xmm8                       /* 0.0 */
    maxsd   %xmm8, %xmm7                       /* a_j */
    movapd  %xmm4, %xmm10                      /* eps again */
    movsd   4(\base), %xmm11                   /* p_j */
    mulsd   5(\base), %xmm11                   /* gamma_j * p_j */
    divsd   %xmm11, %xmm10                     /* Z_j */
    movsd   C075(%rip), %xmm12                 /* 0.75 */
    subsd   %xmm10, %xmm12                     /* 0.75 - Z_j */
    divsd   C050(%rip), %xmm12                 /* / 0.5 */
    minsd   C1(%rip), %xmm12                   /* min(1, ...) */
    maxsd   %xmm7, %xmm12                      /* candidate = max(a_j, ...) */
    movsd   8(\base), %xmm3                    /* u_{j+1} */
    comisd  -6(\base), %xmm3                   /* u_{j+1} vs u_{j-1} */
    jae     .Lno_drop\@                        /* u_{j+1} >= u_{j-1} -> f = 1 */
    movapd  %xmm12, %xmm13
    jmp     .Lf_done\@
.Lno_drop\@:
    movsd   C1(%rip), %xmm13                   /* f_j = 1.0 */
.Lf_done\@:
.endm

    .globl spark_flattening
    .type  spark_flattening, @function
spark_flattening:
    /* %rdi = n, %rsi = q, %rdx = flat */

    movq    ABSMASK(%rip), %xmm9               /* absolute-value mask */

    /* base pointer = q + 7*(j+3); start with j = -1  =>  q + 14 */
    leaq    14(%rsi), %r10

    /* f_{-1} -> %xmm14 (window slot f_{j-2}) */
    COMPUTE_F %r10
    movapd  %xmm13, %xmm14
    addq    $7, %r10

    /* f_0 -> %xmm15 (window slot f_{j-1}) */
    COMPUTE_F %r10
    movapd  %xmm13, %xmm15
    addq    $7, %r10

    /* main loop: j = 1 .. n, emit flat[j-1] = min(f_{j-2}, f_{j-1}, f_j) */
    movq    %rdi, %rcx
.Lloop:
    COMPUTE_F %r10                              /* f_j -> %xmm13 */

    movapd  %xmm13, %xmm12
    minsd   %xmm15, %xmm12
    minsd   %xmm14, %xmm12
    movsd   %xmm12, (%rdx)
    addq    $8, %rdx

    /* shift window */
    movapd  %xmm15, %xmm14
    movapd  %xmm13, %xmm15
    addq    $7, %r10
    decq    %rcx
    jne     .Lloop

    ret
    .p2align 4
    .size spark_flattening, . - spark_flattening

    .section .rodata
    .align 8
ETAC:     .double 1e-99                        /* eta */
ABSMASK:  .quad  0x7fffffffffffffff
C085:     .double 0.85
C075:     .double 0.75
C010:     .double 0.10                         /* 0.85 - 0.75 */
C050:     .double 0.50                         /* 0.75 - 0.25 */
C1:       .double 1.0
