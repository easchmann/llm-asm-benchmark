/* spark_flattening.S
 *
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * Computes the flattening coefficient for cells 0..n-1 of a 1D hydro
 * state array q (7 doubles per cell: rho, u, v, w, p, gamma, e),
 * cells indexed -3..n+2, value v of cell j at q[7*(j+3)+v].
 *
 * For j in {i-1, i, i+1}:
 *   dp1   = |p_{j+1} - p_{j-1}|
 *   dp2   = |p_{j+2} - p_{j-2}|
 *   b_j   = dp1 / max(1e-99, dp2)
 *   Z_j   = dp1 / (gamma_j * p_j)
 *   a_j   = max(0, min(1, (0.85 - b_j)/0.1))
 *   f_j   = max(a_j, min(1, (0.75 - Z_j)/0.5))  if u_{j+1} < u_{j-1}
 *   f_j   = 1                                   otherwise
 *   flat_i = min(f_{i-1}, f_i, f_{i+1})
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI. SSE2 only.
 */

    .section .rodata
    .p2align 4
.Labs:                              /* mask to clear sign bits (|x|) */
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Leta:
    .double 1e-99                   /* eta */
.Lp85:
    .double 0.85
.Lp75:
    .double 0.75
.Lten:
    .double 10.0                    /* 1/(0.85-0.75) */
.Ltwo:
    .double 2.0                     /* 1/(0.75-0.25) */
.Lzero:
    .double 0.0
.Lone:
    .double 1.0

    .text
    .p2align 4
    .globl spark_flattening
    .type  spark_flattening, @function
spark_flattening:
    /* %rdi = n, %rsi = q, %rdx = flat */

    /* load constants (all xmm registers are caller-saved under SysV) */
    movsd .Leta(%rip),  %xmm8       /* eta  = 1e-99 */
    movsd .Lp85(%rip),  %xmm9       /* 0.85 */
    movsd .Lp75(%rip),  %xmm10      /* 0.75 */
    movsd .Lten(%rip),  %xmm11      /* 10.0 */
    movsd .Ltwo(%rip),  %xmm12      /* 2.0  */
    movsd .Lzero(%rip), %xmm13      /* 0.0  */
    movsd .Lone(%rip),  %xmm14      /* 1.0  */

    xorl  %eax, %eax                /* i = 0 */
    /* byte base of cell (j+3) for j = i-1 is q + 56*(i+2); for i = 0: q+112 */
    leaq  112(%rsi), %r10

.Li_loop:
    /* every f_j <= 1 (a_j <= 1 and the fz term is min'ed with 1, or f_j = 1),
       so the running minimum may start at 1.0 */
    movsd %xmm14, %xmm0             /* fmin = 1.0 */
    movq  %r10, %r11                /* %r11 -> byte base of cell j-1+3 */
    movl  $3, %ecx                  /* three j values: i-1, i, i+1 */

.Lj_loop:
    /* dp1 = |p_{j+1} - p_{j-1}| ;  p_{j+1} at +88, p_{j-1} at -24 */
    movsd 88(%r11), %xmm1
    subsd -24(%r11), %xmm1
    andpd .Labs(%rip), %xmm1

    /* dp2 = |p_{j+2} - p_{j-2}| ;  p_{j+2} at +144, p_{j-2} at -80 */
    movsd 144(%r11), %xmm2
    subsd -80(%r11), %xmm2
    andpd .Labs(%rip), %xmm2

    /* b_j = dp1 / max(eta, dp2) */
    maxsd %xmm8, %xmm2              /* denom = max(eta, dp2) */
    movapd %xmm1, %xmm3
    divsd %xmm2, %xmm3              /* %xmm3 = b_j */

    /* Z_j = dp1 / (gamma_j * p_j) ; gamma at +40, p at +32 */
    movsd 40(%r11), %xmm4
    mulsd 32(%r11), %xmm4           /* gamma_j * p_j > 0 */
    divsd %xmm4, %xmm1              /* %xmm1 = Z_j */

    /* a_j = max(0, min(1, (0.85 - b_j) * 10)) */
    movapd %xmm9, %xmm5
    subsd %xmm3, %xmm5              /* 0.85 - b_j */
    mulsd %xmm11, %xmm5             /* (0.85 - b_j)/0.1 */
    minsd %xmm14, %xmm5             /* min(1, ...) */
    maxsd %xmm13, %xmm5             /* max(0, ...) */

    /* fz = min(1, (0.75 - Z_j) * 2) */
    movapd %xmm10, %xmm6
    subsd %xmm1, %xmm6              /* 0.75 - Z_j */
    mulsd %xmm12, %xmm6             /* (0.75 - Z_j)/0.5 */
    minsd %xmm14, %xmm6             /* min(1, ...) */

    /* shock test: u_{j+1} < u_{j-1} ? ; u_{j+1} at +64, u_{j-1} at -48 */
    movsd 64(%r11), %xmm7
    comisd -48(%r11), %xmm7
    jb .Lshock

    /* f_j = 1: cannot lower a minimum that started at 1.0 -> skip */
    jmp .Lnext_j

.Lshock:
    maxsd %xmm6, %xmm5              /* f_j = max(a_j, fz) */
    minsd %xmm5, %xmm0              /* fmin = min(fmin, f_j) */

.Lnext_j:
    addq $56, %r11                  /* next cell (j += 1) */
    decl %ecx
    jnz .Lj_loop

    movsd %xmm0, (%rdx)             /* flat[i] = min(f_{i-1}, f_i, f_{i+1}) */
    addq $8, %rdx
    addq $56, %r10
    incl %eax
    cmpq %rdi, %rax
    jl .Li_loop

    ret
.Lfe1:
    .size spark_flattening, .Lfe1-spark_flattening
