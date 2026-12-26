/* spark_flattening: x86-64 GNU as (AT&T), System V ABI
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * Register use:
 *   rdi = n, rsi = q, rdx = flat
 *   r8  = i (outer loop)
 *   r10 = q + 56*(i+2), cell base for ii = i-1
 *   rax = cell base for current ii, i.e. q + 56*(ii+3)
 *   rcx = inner loop counter (3 iterations)
 *   xmm8 = m, xmm13 = 0.85 - 0.75 (computed at run time, exact)
 *
 * Each cell has 7 doubles (56 bytes). Offsets from cell base rax:
 *   VELX(ii)=8, PRES(ii)=32, GAMC(ii)=40
 *   PRES(ii+1)=88, PRES(ii-1)=-24, PRES(ii+2)=144, PRES(ii-2)=-80
 *   VELX(ii+1)=64, VELX(ii-1)=-48
 *
 * minsd/maxsd operand order reproduces the C ternaries (including NaN
 * behaviour). Divisions are kept as divisions so rounding matches C.
 */

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    test    %rdi, %rdi
    jle     .Ldone

    movsd   .LC085(%rip), %xmm13
    subsd   .LC075(%rip), %xmm13        /* xmm13 = 0.85 - 0.75 */

    xor     %r8d, %r8d                  /* i = 0 */
    lea     112(%rsi), %r10             /* q + 56*(0+2) */

.Louter:
    movsd   .LC1(%rip), %xmm8           /* m = 1.0 */
    mov     %r10, %rax                  /* cell base for ii = i-1 */
    mov     $3, %ecx

.Linner:
    /* dp = P(ii+1) - P(ii-1) */
    movsd   88(%rax), %xmm0
    subsd   -24(%rax), %xmm0
    /* dp2 = P(ii+2) - P(ii-2) */
    movsd   144(%rax), %xmm1
    subsd   -80(%rax), %xmm1
    /* ad = |dp| in xmm2, ad2 = |dp2| in xmm1 */
    movapd  %xmm0, %xmm2
    andpd   .LABS(%rip), %xmm2
    andpd   .LABS(%rip), %xmm1
    /* d = ad2 > 1e-99 ? ad2 : 1e-99 */
    movsd   .LC1E99(%rip), %xmm3
    ucomisd %xmm3, %xmm1
    ja      .Lkeep
    movapd  %xmm3, %xmm1
.Lkeep:
    /* beta = ad / d in xmm4 */
    movapd  %xmm2, %xmm4
    divsd   %xmm1, %xmm4
    /* z = ad / (GAMC(ii) * PRES(ii)) in xmm2 */
    movsd   40(%rax), %xmm5
    mulsd   32(%rax), %xmm5
    divsd   %xmm5, %xmm2
    /* f = (0.85 - beta) / (0.85 - 0.75) */
    movsd   .LC085(%rip), %xmm0
    subsd   %xmm4, %xmm0
    divsd   %xmm13, %xmm0
    minsd   .LC1(%rip), %xmm0           /* f = f < 1.0 ? f : 1.0 */
    maxsd   .LC0(%rip), %xmm0           /* f = f > 0.0 ? f : 0.0 */

    /* if (VELX(ii+1) < VELX(ii-1)) <=> VELX(ii-1) > VELX(ii+1) */
    movsd   -48(%rax), %xmm7
    ucomisd 64(%rax), %xmm7
    ja      .Lvel
    movsd   .LC1(%rip), %xmm0           /* else f = 1.0 */
    jmp     .Ljoin

.Lvel:
    /* fz = (0.75 - z) / (0.75 - 0.25), where 0.75 - 0.25 = 0.5 */
    movsd   .LC075(%rip), %xmm7
    subsd   %xmm2, %xmm7
    divsd   .LC05(%rip), %xmm7
    minsd   .LC1(%rip), %xmm7           /* fz = fz < 1.0 ? fz : 1.0 */
    maxsd   %xmm7, %xmm0                /* f = f > fz ? f : fz */

.Ljoin:
    minsd   %xmm0, %xmm8                /* m = m < f ? m : f */

    add     $56, %rax
    dec     %ecx
    jnz     .Linner

    movsd   %xmm8, (%rdx,%r8,8)         /* flat[i] = m */
    add     $56, %r10
    inc     %r8
    cmp     %rdi, %r8
    jb      .Louter

.Ldone:
    ret

    .size spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 4
.LABS:
    .quad 0x7fffffffffffffff, 0x7fffffffffffffff
    .p2align 3
.LC0:
    .double 0.0
.LC1:
    .double 1.0
.LC05:
    .double 0.5
.LC075:
    .double 0.75
.LC085:
    .double 0.85
.LC1E99:
    .double 1e-99

    .section .note.GNU-stack,"",@progbits
