/* ni_flattening: x86-64 SysV, AT&T syntax, SSE2 only.
 *
 * void ni_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * G = 2, 7 doubles per cell.
 * Field offsets (bytes): DENS=0 VELX=8 VELY=16 VELZ=24 PRES=32 GAMC=40 RHOE=48
 * Cell i base address  : p = q + 56*(i+2)
 */

    .section .rodata
    .align 8
.Lc_eps:    .double 1e-99
.Lc_085:    .double 0.85
.Lc_010:    .double 0.10
.Lc_075:    .double 0.75
.Lc_050:    .double 0.50
.Lc_one:    .double 1.0
.Lc_zero:   .double 0.0
    .align 8
.Lc_absmask:
    .quad 0x7fffffffffffffff

    .text
    .globl ni_flattening
    .type ni_flattening,@function
ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* load constants into fixed xmm regs, kept for the whole loop */
    movsd   .Lc_eps(%rip), %xmm8
    movsd   .Lc_085(%rip), %xmm9
    movsd   .Lc_010(%rip), %xmm10
    movsd   .Lc_075(%rip), %xmm11
    movsd   .Lc_050(%rip), %xmm12
    movsd   .Lc_one(%rip), %xmm13
    movsd   .Lc_zero(%rip), %xmm14
    movq    .Lc_absmask(%rip), %xmm15

    movq    %rsi, %rax      /* rax = p, will point at cell i's base */
    addq    $112, %rax      /* i = 0 -> p = q + 56*2 */
    movq    %rdx, %r8       /* r8 = &flat[i] */
    movq    %rdi, %r9       /* r9 = remaining count */

.Lloop:
    /* dp = fabs(Q(i+1,PRES) - Q(i-1,PRES)) */
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    andpd   %xmm15, %xmm0

    /* dp2 = fabs(Q(i+2,PRES) - Q(i-2,PRES)), clamped to >= eps */
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    andpd   %xmm15, %xmm1
    maxsd   %xmm8, %xmm1

    /* b = dp / dp2 */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2

    /* z = dp / (Q(i,GAMC) * Q(i,PRES)) */
    movsd   40(%rax), %xmm3
    mulsd   32(%rax), %xmm3
    movapd  %xmm0, %xmm4
    divsd   %xmm3, %xmm4

    /* a = clamp((0.85 - b) / 0.10, 0, 1) */
    movapd  %xmm9, %xmm5
    subsd   %xmm2, %xmm5
    divsd   %xmm10, %xmm5
    minsd   %xmm13, %xmm5
    maxsd   %xmm14, %xmm5

    /* condition: Q(i+1,VELX) < Q(i,VELX) */
    movsd   64(%rax), %xmm6     /* velx(i+1) */
    movsd   8(%rax), %xmm7      /* velx(i)   */
    comisd  %xmm7, %xmm6
    jb      .Lcompute_fz

    movapd  %xmm13, %xmm0       /* f = 1.0 */
    jmp     .Lstore

.Lcompute_fz:
    movapd  %xmm11, %xmm6
    subsd   %xmm4, %xmm6
    divsd   %xmm12, %xmm6
    minsd   %xmm13, %xmm6       /* fz = min((0.75-z)/0.50, 1.0) */
    maxsd   %xmm5, %xmm6        /* f = max(a, fz) */
    movapd  %xmm6, %xmm0

.Lstore:
    minsd   %xmm13, %xmm0       /* flat[i] = min(f, 1.0) */
    movsd   %xmm0, (%r8)

    addq    $56, %rax
    addq    $8, %r8
    decq    %r9
    jnz     .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening
