/* ni_flattening: x86-64 GNU as, AT&T syntax, System V ABI.
 *   rdi = n, rsi = q, rdx = flat
 *
 * Register use:
 *   rsi  - points at Q(i,0); advances by 56 bytes (one cell) per iteration
 *   rcx  - loop index i
 *   xmm8 - |.| sign-clear mask
 *   xmm9..xmm15 - constants (1e-99, 0.85, 0.10, 1.0, 0.0, 0.75, 0.50)
 *
 * Min/max are done with minsd/maxsd, whose operand order reproduces the
 * C ternaries exactly (including NaN handling). Divisions are done as
 * divisions, not multiplications by reciprocals, so results match bit-for-bit.
 *
 * Cell offsets relative to rsi (Q(i+k,v) = rsi + 56*k + 8*v):
 *   PRES(i+1)=88, PRES(i-1)=-24, PRES(i+2)=144, PRES(i-2)=-80,
 *   PRES(i)=32, GAMC(i)=40, VELX(i)=8, VELX(i+1)=64
 */

    .text
    .globl ni_flattening
    .type ni_flattening, @function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    movabsq $0x7fffffffffffffff, %rax
    movq    %rax, %xmm8
    movsd   .LC_tiny(%rip), %xmm9       /* 1e-99 */
    movsd   .LC_085(%rip),  %xmm10      /* 0.85  */
    movsd   .LC_010(%rip),  %xmm11      /* 0.10  */
    movsd   .LC_one(%rip),  %xmm12      /* 1.0   */
    movsd   .LC_zero(%rip), %xmm13      /* 0.0   */
    movsd   .LC_075(%rip),  %xmm14      /* 0.75  */
    movsd   .LC_050(%rip),  %xmm15      /* 0.50  */

    addq    $112, %rsi                  /* rsi -> Q(0,0) (cell 0 is at index 2) */
    xorl    %ecx, %ecx                  /* i = 0 */

.Lloop:
    /* dp = |P(i+1) - P(i-1)| */
    movsd   88(%rsi), %xmm0
    subsd   -24(%rsi), %xmm0
    andpd   %xmm8, %xmm0                /* xmm0 = dp */

    /* dp2 = |P(i+2) - P(i-2)|, clamped: dp2 > 1e-99 ? dp2 : 1e-99 */
    movsd   144(%rsi), %xmm1
    subsd   -80(%rsi), %xmm1
    andpd   %xmm8, %xmm1
    maxsd   %xmm9, %xmm1                /* xmm1 = dp2c */

    /* b = dp / dp2c */
    movapd  %xmm0, %xmm2
    divsd   %xmm1, %xmm2                /* xmm2 = b */

    /* z = dp / (GAMC(i) * PRES(i)) */
    movsd   40(%rsi), %xmm3
    mulsd   32(%rsi), %xmm3
    divsd   %xmm3, %xmm0                /* xmm0 = z */

    /* a = (0.85 - b) / 0.10, clamped to [0,1] */
    movapd  %xmm10, %xmm1
    subsd   %xmm2, %xmm1
    divsd   %xmm11, %xmm1               /* xmm1 = a */
    minsd   %xmm12, %xmm1               /* a < 1 ? a : 1 */
    maxsd   %xmm13, %xmm1               /* a > 0 ? a : 0 */

    /* if (VELX(i+1) < VELX(i)) -- ja is false on unordered (NaN) */
    movsd   8(%rsi), %xmm4              /* VELX(i) */
    comisd  64(%rsi), %xmm4             /* flags from VELX(i) ? VELX(i+1) */
    ja      .Lcalc

    /* f = 1.0 -> flat = 1.0 */
    movsd   %xmm12, (%rdx,%rcx,8)
    jmp     .Lnext

.Lcalc:
    /* fz = (0.75 - z) / 0.50, clamped to <= 1 */
    movapd  %xmm14, %xmm3
    subsd   %xmm0, %xmm3
    divsd   %xmm15, %xmm3
    minsd   %xmm12, %xmm3               /* fz < 1 ? fz : 1 */

    /* f = a > fz ? a : fz */
    maxsd   %xmm3, %xmm1

    /* flat = f < 1 ? f : 1 */
    minsd   %xmm12, %xmm1
    movsd   %xmm1, (%rdx,%rcx,8)

.Lnext:
    addq    $56, %rsi
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .p2align 3
.LC_tiny:  .double 1e-99
.LC_085:   .double 0.85
.LC_010:   .double 0.10
.LC_one:   .double 1.0
.LC_zero:  .double 0.0
.LC_075:   .double 0.75
.LC_050:   .double 0.50

    .section .note.GNU-stack,"",@progbits
