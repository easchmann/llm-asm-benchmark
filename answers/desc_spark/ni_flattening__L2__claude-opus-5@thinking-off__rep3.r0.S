    .text
    .globl ni_flattening
    .type ni_flattening, @function

/*
 * void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell layout: 7 doubles per cell: rho, u, v, w, p, gamma, e
 *   offset 0  : density
 *   offset 8  : x-velocity
 *   offset 32 : pressure
 *   offset 40 : gamma
 *
 * Cell i data starts at q + 56*(i+2).
 * Relative to base r = q + 56*i (i.e. cell i-2):
 *   cell i-2 : r + 0
 *   cell i-1 : r + 56
 *   cell i   : r + 112
 *   cell i+1 : r + 168
 *   cell i+2 : r + 224
 */
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %rax              /* rax = running base = q + 56*i */
    xorq    %rcx, %rcx              /* i = 0 */

    /* constants */
    vmovsd  .Leta(%rip),   %xmm10   /* 1e-99 */
    vmovsd  .Lc085(%rip),  %xmm11   /* 0.85  */
    vmovsd  .Linv10(%rip), %xmm12   /* 1/(0.85-0.75) = 10.0 */
    vmovsd  .Lc075(%rip),  %xmm13   /* 0.75  */
    vmovsd  .Linv05(%rip), %xmm14   /* 1/(0.75-0.25) = 2.0 */
    vmovsd  .Lone(%rip),   %xmm15   /* 1.0   */
    vxorpd  %xmm9, %xmm9, %xmm9     /* 0.0   */

.Lloop:
    /* ---- Delta p_i = |p_{i+1} - p_{i-1}| ---- */
    vmovsd  168+32(%rax), %xmm0     /* p_{i+1} */
    vsubsd   56+32(%rax), %xmm0, %xmm0
    vandpd  .Labs(%rip), %xmm0, %xmm0   /* dp = |...| */

    /* ---- u_{i+1} < u_i ? ---- */
    vmovsd  168+8(%rax), %xmm1      /* u_{i+1} */
    vmovsd  112+8(%rax), %xmm2      /* u_i */
    vcomisd %xmm1, %xmm2            /* compare u_i vs u_{i+1} */
    jbe     .Lflat_one              /* if !(u_i > u_{i+1}) or unordered -> f = 1 */

    /* ---- b_i = dp / max(eta, |p_{i+2} - p_{i-2}|) ---- */
    vmovsd  224+32(%rax), %xmm3     /* p_{i+2} */
    vsubsd     0+32(%rax), %xmm3, %xmm3
    vandpd  .Labs(%rip), %xmm3, %xmm3
    vmaxsd  %xmm10, %xmm3, %xmm3    /* max(eta, |..|) */
    vdivsd  %xmm3, %xmm0, %xmm4     /* b_i */

    /* ---- a_i = max(0, min(1, (0.85 - b)/0.10)) ---- */
    vsubsd  %xmm4, %xmm11, %xmm4    /* 0.85 - b */
    vmulsd  %xmm12, %xmm4, %xmm4    /* * 10 */
    vminsd  %xmm15, %xmm4, %xmm4    /* min(1, .) */
    vmaxsd  %xmm9,  %xmm4, %xmm4    /* max(0, .) */

    /* ---- Z_i = dp / (gamma_i * p_i) ---- */
    vmovsd  112+40(%rax), %xmm5     /* gamma_i */
    vmulsd  112+32(%rax), %xmm5, %xmm5  /* gamma_i * p_i */
    vdivsd  %xmm5, %xmm0, %xmm6     /* Z_i */

    /* ---- min(1, (0.75 - Z)/0.50) ---- */
    vsubsd  %xmm6, %xmm13, %xmm6
    vmulsd  %xmm14, %xmm6, %xmm6
    vminsd  %xmm15, %xmm6, %xmm6

    /* ---- f_i = max(a_i, .) ---- */
    vmaxsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx, %rcx, 8)
    jmp     .Lnext

.Lflat_one:
    vmovsd  %xmm15, (%rdx, %rcx, 8)

.Lnext:
    addq    $56, %rax
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret
    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labs:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
.Leta:
    .double 1e-99
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Linv10:
    .double 10.0
.Linv05:
    .double 2.0
.Lone:
    .double 1.0
