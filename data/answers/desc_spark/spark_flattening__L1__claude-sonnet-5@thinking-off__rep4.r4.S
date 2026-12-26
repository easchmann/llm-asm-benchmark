/*
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * Memory layout: q holds n+6 cells, indices -3..n+2, 7 doubles per cell:
 *   field 0 = density, field 1 = x-velocity, field 2 = y-velocity,
 *   field 3 = z-velocity, field 4 = pressure, field 5 = gamma,
 *   field 6 = internal energy per unit volume.
 * Cell i is stored starting at q plus 7 times (i+3) doubles.
 *
 * flat[i] is the min over j in {i-1, i, i+1} of f(j), where:
 *   d1 = abs(p[j+1] - p[j-1])
 *   d2 = abs(p[j+2] - p[j-2])
 *   beta = d1 / max(d2, 1e-99)
 *   zz = d1 / (gamma[j] * p[j])
 *   f0 = clamp01((0.85 - beta) / 0.10)
 *   if u[j+1] < u[j-1]:
 *       f = max(f0, clamp01((0.75 - zz) / 0.50))
 *   else:
 *       f = 1
 *
 * SysV AMD64 calling convention: rdi = n, rsi = q, rdx = flat
 */

.globl spark_flattening
.text

spark_flattening:
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r10            /* r10 = n */
    mov     %rsi, %r9
    add     $168, %r9              /* r9 = q + 168, pointer to cell 0 record */
    mov     %rdx, %r11             /* r11 = flat pointer */
    xor     %rax, %rax             /* i = 0 */

.Louter:
    lea     -56(%r9), %r8
    call    .Lcompute_f
    vmovsd  %xmm0, %xmm0, %xmm1    /* m = f(i-1) */

    mov     %r9, %r8
    call    .Lcompute_f
    vminsd  %xmm0, %xmm1, %xmm1

    lea     56(%r9), %r8
    call    .Lcompute_f
    vminsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%r11)

    add     $56, %r9
    add     $8, %r11
    inc     %rax
    cmp     %r10, %rax
    jl      .Louter

.Ldone:
    ret

/*
 * .Lcompute_f computes f for the cell whose record starts at r8.
 * Fields relative to r8 (each field 8 bytes, 7 fields per cell = 56 bytes per record):
 *   p[j]     at r8 + 32
 *   gamma[j] at r8 + 40
 *   p[j-1]   at r8 - 24
 *   p[j+1]   at r8 + 88
 *   p[j-2]   at r8 - 80
 *   p[j+2]   at r8 + 144
 *   u[j-1]   at r8 - 48
 *   u[j+1]   at r8 + 64
 *
 * Result returned in xmm0. Clobbers xmm0-xmm7. Preserves all GPRs.
 */
.Lcompute_f:
    vmovsd  88(%r8), %xmm0        /* p[j+1] */
    vmovsd  -24(%r8), %xmm2       /* p[j-1] */
    vsubsd  %xmm2, %xmm0, %xmm3
    vandpd  .Lfabs_mask(%rip), %xmm3, %xmm3   /* d1 */

    vmovsd  144(%r8), %xmm4       /* p[j+2] */
    vmovsd  -80(%r8), %xmm5       /* p[j-2] */
    vsubsd  %xmm5, %xmm4, %xmm6
    vandpd  .Lfabs_mask(%rip), %xmm6, %xmm6   /* d2 */

    vmovsd  .Ltiny2(%rip), %xmm7
    vmaxsd  %xmm7, %xmm6, %xmm6   /* max(d2, 1e-99) */
    vdivsd  %xmm6, %xmm3, %xmm1   /* beta */

    vmovsd  32(%r8), %xmm4        /* p[j] */
    vmovsd  40(%r8), %xmm5        /* gamma[j] */
    vmulsd  %xmm4, %xmm5, %xmm5   /* gamma[j]*p[j] */
    vdivsd  %xmm5, %xmm3, %xmm2   /* zz */

    vmovsd  .Lk85_2(%rip), %xmm4
    vsubsd  %xmm1, %xmm4, %xmm4    /* 0.85 - beta */
    vmovsd  .Linv_denom1_2(%rip), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4    /* times 10 */
    vmovsd  .Lzero2(%rip), %xmm5
    vmaxsd  %xmm5, %xmm4, %xmm4
    vmovsd  .Lone2(%rip), %xmm5
    vminsd  %xmm5, %xmm4, %xmm4    /* f0 */

    vmovsd  64(%r8), %xmm6         /* u[j+1] */
    vmovsd  -48(%r8), %xmm7        /* u[j-1] */
    vcomisd %xmm7, %xmm6
    jb      .Lused_z

    vmovsd  .Lone2(%rip), %xmm0
    ret

.Lused_z:
    vmovsd  .Lk75_2(%rip), %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5     /* 0.75 - zz */
    vmovsd  .Linv_denom2_2(%rip), %xmm6
    vmulsd  %xmm6, %xmm5, %xmm5     /* times 2 */
    vmovsd  .Lzero2(%rip), %xmm6
    vmaxsd  %xmm6, %xmm5, %xmm5
    vmovsd  .Lone2(%rip), %xmm6
    vminsd  %xmm6, %xmm5, %xmm5     /* f1 */

    vmaxsd  %xmm5, %xmm4, %xmm0     /* f = max(f0, f1) */
    ret

.section .rodata
.align 16
.Lfabs_mask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

.align 8
.Ltiny2:            .double 1e-99
.Lzero2:            .double 0.0
.Lone2:             .double 1.0
.Lk85_2:            .double 0.85
.Lk75_2:            .double 0.75
.Linv_denom1_2:     .double 10.0
.Linv_denom2_2:     .double 2.0
