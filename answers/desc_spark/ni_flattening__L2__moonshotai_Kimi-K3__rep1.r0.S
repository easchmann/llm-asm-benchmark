/* ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat  (System V AMD64 ABI)
 *
 * Cell i (0 <= i < n) lives at q + 7*(i+2) doubles.  With a walk
 * pointer rs = q + 56*i (bytes), the fields needed for cell i are:
 *   p_{i-2} : 32 bytes      p_{i-1} : 88       p_i : 144
 *   p_{i+1} : 200 bytes     p_{i+2} : 256
 *   u_i     : 120 bytes     u_{i+1} : 176
 *   gamma_i : 152 bytes
 */
    .text
    .p2align 4
    .globl  ni_flattening
    .type   ni_flattening, @function
ni_flattening:
    /* constants kept in registers */
    vmovsd  .Lc085(%rip), %xmm12
    vsubsd  .Lc075(%rip), %xmm12, %xmm12  /* xmm12 = (0.85 - 0.75), the double 0x1.9999999999998p-4 */
    vmovsd  .Lc085(%rip), %xmm13          /* xmm13 = 0.85 */
    vmovsd  .Lc075(%rip), %xmm14          /* xmm14 = 0.75 */
    vmovsd  .Lone(%rip),  %xmm15          /* xmm15 = 1.0  */
    vxorpd  %xmm3, %xmm3, %xmm3           /* xmm3  = 0.0  */

    xorl    %ecx, %ecx                    /* i = 0 */
    .p2align 4
.Lloop:
    /* dp = |p_{i+1} - p_{i-1}| */
    vmovsd  200(%rsi), %xmm5
    vsubsd  88(%rsi), %xmm5, %xmm5
    vandpd  .Labs(%rip), %xmm5, %xmm5

    /* denom = max(eta, |p_{i+2} - p_{i-2}|) */
    vmovsd  256(%rsi), %xmm1
    vsubsd  32(%rsi), %xmm1, %xmm1
    vandpd  .Labs(%rip), %xmm1, %xmm1
    vmaxsd  .Leta(%rip), %xmm1, %xmm1

    /* b = dp / denom */
    vdivsd  %xmm1, %xmm5, %xmm0

    /* a = max(0, min(1, (0.85 - b) / (0.85 - 0.75))) */
    vmovapd %xmm13, %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vdivsd  %xmm12, %xmm2, %xmm2
    vminsd  %xmm15, %xmm2, %xmm2
    vmaxsd  %xmm3, %xmm2, %xmm2           /* xmm2 = a */

    /* Z = dp / (gamma_i * p_i) */
    vmovsd  152(%rsi), %xmm4
    vmulsd  144(%rsi), %xmm4, %xmm4
    vdivsd  %xmm4, %xmm5, %xmm6

    /* c = min(1, (0.75 - Z) / (0.75 - 0.25))   (0.75-0.25 == 0.5 exactly) */
    vmovapd %xmm14, %xmm7
    vsubsd  %xmm6, %xmm7, %xmm7
    vdivsd  .Lc05(%rip), %xmm7, %xmm7
    vminsd  %xmm15, %xmm7, %xmm7          /* xmm7 = c */

    /* f0 = max(a, c) */
    vmaxsd  %xmm7, %xmm2, %xmm2

    /* mask = (u_{i+1} < u_i) ? all-ones : 0 */
    vmovsd  176(%rsi), %xmm10
    vcmpltsd 120(%rsi), %xmm10, %xmm10

    /* f = mask ? f0 : 1.0 */
    vpand   %xmm10, %xmm2, %xmm2          /* f0 & mask */
    vpandn  %xmm15, %xmm10, %xmm10        /* ~mask & 1.0 */
    vpor    %xmm10, %xmm2, %xmm2

    vmovsd  %xmm2, (%rdx)                 /* flat[i] = f */

    addq    $56, %rsi                     /* next cell: 7 doubles */
    addq    $8, %rdx
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop
    ret
    .size   ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 4
.Labs:
    .quad   0x7fffffffffffffff
    .quad   0x7fffffffffffffff
.Lc085:
    .double 0.85
.Lc075:
    .double 0.75
.Lone:
    .double 1.0
.Lc05:
    .double 0.5
.Leta:
    .double 1e-99

    .section .note.GNU-stack,"",@progbits
