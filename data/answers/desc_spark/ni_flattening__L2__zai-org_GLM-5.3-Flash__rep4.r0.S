/* ni_flattening(long n, const double *q, double *flat)
   GNU assembler, AT&T syntax, x86-64 System V.
   Uses only scalar SSE2 double arithmetic.

   Per-cell data (cell index j) lives at q + 56*(j+2) + 8*v.
   Relative to the loop base pointer rsi = q + 56*i:
     p_{i-2} : +32    p_{i-1} : +88    p_i     : +144
     p_{i+1} : +200   p_{i+2} : +256
     u_i     : +120   u_{i+1} : +176   gamma_i : +152
*/

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
.Leta:
    .double 1e-99
.Lone:
    .double 1.0
.Lzero:
    .double 0.0
.Lc85:
    .double 0.85
.Lten:
    .double 10.0
.Lc75:
    .double 0.75
.Ltwo:
    .double 2.0

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    /* %rdi = n, %rsi = q, %rdx = flat */
    mov    %rdi, %rax              /* countdown counter = n */
    test   %rax, %rax
    jz     .Ldone

.Lloop:
    /* dp = |p_{i+1} - p_{i-1}| */
    movsd  200(%rsi), %xmm0        /* p_{i+1} */
    subsd  88(%rsi), %xmm0         /* p_{i+1} - p_{i-1} */
    andpd  .Labsmask(%rip), %xmm0  /* dp */
    movapd %xmm0, %xmm7            /* save dp */

    /* denom = max(eta, |p_{i+2} - p_{i-2}|); b = dp / denom */
    movsd  256(%rsi), %xmm2        /* p_{i+2} */
    subsd  32(%rsi), %xmm2         /* p_{i+2} - p_{i-2} */
    andpd  .Labsmask(%rip), %xmm2
    maxsd  .Leta(%rip), %xmm2      /* denom */
    divsd  %xmm2, %xmm0            /* xmm0 = b */

    /* a = max(0, min(1, (0.85 - b) * 10)) */
    movsd  .Lc85(%rip), %xmm3
    subsd  %xmm0, %xmm3            /* 0.85 - b */
    mulsd  .Lten(%rip), %xmm3      /* (0.85 - b) / 0.10 */
    minsd  .Lone(%rip), %xmm3
    maxsd  .Lzero(%rip), %xmm3     /* a */

    /* Z = dp / (gamma_i * p_i) */
    movsd  152(%rsi), %xmm4        /* gamma_i */
    mulsd  144(%rsi), %xmm4        /* gamma_i * p_i */
    movsd  %xmm7, %xmm5
    divsd  %xmm4, %xmm5            /* Z */

    /* t = min(1, (0.75 - Z) * 2) */
    movsd  .Lc75(%rip), %xmm6
    subsd  %xmm5, %xmm6            /* 0.75 - Z */
    mulsd  .Ltwo(%rip), %xmm6      /* (0.75 - Z) / 0.25 */
    minsd  .Lone(%rip), %xmm6

    /* f = max(a, t) */
    maxsd  %xmm6, %xmm3

    /* if !(u_{i+1} < u_i) then f = 1 */
    movsd  120(%rsi), %xmm1        /* u_i */
    movsd  176(%rsi), %xmm0        /* u_{i+1} */
    comisd %xmm0, %xmm1            /* compare u_i with u_{i+1} */
    ja     1f                      /* u_i > u_{i+1}  <=>  u_{i+1} < u_i */
    movsd  .Lone(%rip), %xmm3
1:
    movsd  %xmm3, (%rdx)           /* flat[i] = f */

    add    $56, %rsi               /* advance one cell in q */
    add    $8, %rdx                /* advance one element in flat */
    dec    %rax
    jnz    .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening
