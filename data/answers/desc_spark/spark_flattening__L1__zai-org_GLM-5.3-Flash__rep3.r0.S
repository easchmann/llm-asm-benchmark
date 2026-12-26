# spark_flattening - flattening detector for a 1D MHD/HD-like scheme.
#
# void spark_flattening(long n, const double *q, double *flat)
#
# System V AMD64 ABI: rdi = n, rsi = q, rdx = flat.
# q: n+6 cells (indices -3 .. n+2), 7 doubles per cell:
#    [0]=rho [1]=u [2]=vy [3]=vz [4]=p [5]=gamma [6]=e
#    cell i, field v -> q[7*(i+3)+v]
#
# Address of field v of cell j relative to r9 (which points at q + 7*j + 14,
# i.e. the base of cell j's data minus 14):
#   p[j-2] : (r9)+4     p[j-1] : (r9)+11    p[j]   : (r9)+18
#   p[j+1] : (r9)+25    p[j+2] : (r9)+32
#   u[j-1] : (r9)+8     u[j+1] : (r9)+22    gamma[j]: (r9)+19
# (r9 advances by 7 doubles = 56 bytes per inner iteration.)

    .text
    .globl  spark_flattening
    .type   spark_flattening, @function
    .p2align 4
spark_flattening:
    # rcx = q + 7*i + 14, starting at i = 0 -> q + 14
    leaq    14(%rsi), %rcx

.Louter_loop:                       # i loop, uses %rdi as countdown
    vmovsd  .Lc_one(%rip), %xmm7    # m = 1.0
    movq    %rcx, %r9               # r9 = base for j = i-1 (k = 0)
    movl    $3, %eax                # three inner iterations

.Linner_loop:                       # j = i-1, i, i+1
    # d1 = |p[j+1] - p[j-1]|
    vmovsd  25(%r9), %xmm0
    vmovsd  11(%r9), %xmm1
    vsubsd  %xmm1, %xmm0, %xmm0
    vandpd  .Lc_abs(%rip), %xmm0, %xmm0     # xmm0 = d1

    # d2 = |p[j+2] - p[j-2]|
    vmovsd  32(%r9), %xmm3
    vmovsd  4(%r9), %xmm4
    vsubsd  %xmm4, %xmm3, %xmm3             # xmm3 = |d2 value|

    # divisor = max(d2, 1e-99)
    vmovsd  .Lc_eps(%rip), %xmm4
    vmaxsd  %xmm3, %xmm4, %xmm4

    # beta = d1 / max(d2, 1e-99)
    vdivsd  %xmm4, %xmm0, %xmm2

    # z = d1 / (gamma[j] * p[j])
    vmovsd  19(%r9), %xmm5
    vmulsd  18(%r9), %xmm5, %xmm5           # gamma[j] * p[j]
    vdivsd  %xmm5, %xmm0, %xmm3             # xmm3 = z

    # f = max(0, min(1, (0.85 - beta) / (0.85 - 0.75)))
    vmovsd  .Lc_085(%rip), %xmm6
    vsubsd  %xmm2, %xmm6, %xmm6
    vdivsd  .Lc_010(%rip), %xmm6, %xmm6
    vminsd  .Lc_one(%rip), %xmm6, %xmm6
    vmaxsd  .Lc_zero(%rip), %xmm6, %xmm6    # xmm6 = f

    # if u[j+1] < u[j-1]:
    #   f = max(f, min(1, (0.75 - z) / (0.75 - 0.25)))
    # else:
    #   f = 1   (equivalent to leaving m unchanged, since f <= 1 always)
    vmovsd  22(%r9), %xmm1                  # u[j+1]
    vcomisd 8(%r9), %xmm1                   # compare with u[j-1]
    jnb     .Lskip_u                        # u[j+1] >= u[j-1] -> f = 1 path

    vmovsd  .Lc_075(%rip), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vdivsd  .Lc_050(%rip), %xmm4, %xmm4
    vminsd  .Lc_one(%rip), %xmm4, %xmm4
    vmaxsd  %xmm4, %xmm6, %xmm6             # f = max(f, min(1, ...))

.Lskip_u:
    # m = min(m, f)
    vminsd  %xmm6, %xmm7, %xmm7

    addq    $56, %r9
    decl    %eax
    jnz     .Linner_loop

    # flat[i] = m
    vmovsd  %xmm7, (%rdx)
    addq    $8, %rdx

    # advance base pointer: q + 7*i + 14 -> q + 7*(i+1) + 14
    addq    $56, %rcx
    decq    %rdi
    jnz     .Louter_loop

    ret
.Lend_spark_flattening:
    .size   spark_flattening, .Lend_spark_flattening - spark_flattening

    .section .rodata
    .p2align 4
.Lc_one:    .double 1.0
.Lc_zero:   .double 0.0
.Lc_010:    .double 0.10        /* 0.85 - 0.75 */
.Lc_050:    .double 0.50        /* 0.75 - 0.25 */
.Lc_075:    .double 0.75
.Lc_085:    .double 0.85
.Lc_eps:    .double 1e-99
    .p2align 4
.Lc_abs:    .quad 0x7fffffffffffffff    /* absolute-value mask */
            .quad 0
