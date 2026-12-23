/* ni_flattening: compute flattening coefficients
 * void ni_flattening(long n, const double *q, double *flat)
 * rdi = n, rsi = q, rdx = flat
 */

    .section .rodata
    .align 16
abs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
    .align 8
c_1e99:
    .double 1e-99
c_085:
    .double 0.85
c_010:
    .double 0.10
c_075:
    .double 0.75
c_050:
    .double 0.50
c_1:
    .double 1.0
c_0:
    .double 0.0

    .text
    .globl ni_flattening
    .type ni_flattening, @function
ni_flattening:
    /* load constants into persistent xmm regs (all xmm regs are caller-saved
       in SysV, safe to use freely, no calls made from here) */
    movapd  abs_mask(%rip), %xmm8
    movsd   c_1e99(%rip), %xmm9
    movsd   c_085(%rip), %xmm10
    movsd   c_010(%rip), %xmm11
    movsd   c_075(%rip), %xmm12
    movsd   c_050(%rip), %xmm13
    movsd   c_1(%rip), %xmm14
    movsd   c_0(%rip), %xmm15

    xorq    %rax, %rax          /* i = 0 */

.Lloop:
    cmpq    %rdi, %rax
    jge     .Ldone

    /* base = q + 56*i + 112  (points at start of cell i, 7 doubles * 8 bytes = 56) */
    movq    %rax, %rcx
    imulq   $56, %rcx
    leaq    112(%rsi,%rcx), %rcx

    /* loads */
    movsd   32(%rcx), %xmm0     /* pres_i */
    movsd   40(%rcx), %xmm1     /* gamc_i */
    movsd   8(%rcx), %xmm2      /* velx_i */

    movsd   88(%rcx), %xmm3     /* pres_ip1 = base+56+32 */
    movsd   -24(%rcx), %xmm4    /* pres_im1 = base-56+32 */
    movsd   144(%rcx), %xmm5    /* pres_ip2 = base+112+32 */
    movsd   -80(%rcx), %xmm6    /* pres_im2 = base-112+32 */

    movsd   64(%rcx), %xmm7     /* velx_ip1 = base+56+8 */

    /* dp = |pres_ip1 - pres_im1| -> xmm3 */
    subsd   %xmm4, %xmm3
    andpd   %xmm8, %xmm3

    /* dp2 = |pres_ip2 - pres_im2| -> xmm5 */
    subsd   %xmm6, %xmm5
    andpd   %xmm8, %xmm5

    /* denom = max(dp2, 1e-99) -> xmm6 */
    movapd  %xmm5, %xmm6
    maxsd   %xmm9, %xmm6

    /* b = dp / denom -> xmm4 */
    movapd  %xmm3, %xmm4
    divsd   %xmm6, %xmm4

    /* gp = gamc_i * pres_i -> xmm1 */
    mulsd   %xmm0, %xmm1

    /* z = dp / gp -> xmm5 */
    movapd  %xmm3, %xmm5
    divsd   %xmm1, %xmm5

    /* a = (0.85 - b)/0.10, clamp [0,1] -> xmm1 */
    movapd  %xmm10, %xmm1
    subsd   %xmm4, %xmm1
    divsd   %xmm11, %xmm1
    minsd   %xmm14, %xmm1
    maxsd   %xmm15, %xmm1

    /* f = 1.0 default -> xmm3 */
    movapd  %xmm14, %xmm3

    /* if (velx_ip1 < velx_i) */
    ucomisd %xmm2, %xmm7
    jb      .Lcond_true
    jmp     .Lskip

.Lcond_true:
    /* fz = (0.75 - z)/0.50, clamp max 1.0 -> xmm6 */
    movapd  %xmm12, %xmm6
    subsd   %xmm5, %xmm6
    divsd   %xmm13, %xmm6
    minsd   %xmm14, %xmm6

    /* f = max(a, fz) -> xmm3 */
    movapd  %xmm1, %xmm3
    maxsd   %xmm6, %xmm3

.Lskip:
    /* flat[i] = min(f, 1.0) */
    minsd   %xmm14, %xmm3
    movsd   %xmm3, (%rdx,%rax,8)

    incq    %rax
    jmp     .Lloop

.Ldone:
    ret

    .size ni_flattening, . - ni_flattening
