/* x86-64 AT&T syntax implementation of spark_flattening
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * SysV AMD64 calling convention:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 */

        .section .rodata
        .align 16
abs_mask:
        .quad   0x7fffffffffffffff, 0x7fffffffffffffff
        .align 8
c_1e99:
        .double 1e-99
c_085:
        .double 0.85
c_075:
        .double 0.75
c_025:
        .double 0.25
c_10:
        .double 1.0
c_00:
        .double 0.0

        .text
        .globl spark_flattening
        .type spark_flattening, @function
spark_flattening:
        /* r8 = n, rax = i (loop var), rdi reused as inner-loop counter */
        mov     %rdi, %r8
        xor     %rax, %rax

.Louter:
        cmp     %r8, %rax
        jge     .Lend

        movsd   c_10(%rip), %xmm15     /* m = 1.0 */
        lea     -1(%rax), %rcx         /* ii = i - 1 */
        mov     $3, %edi               /* inner loop counter: 3 iterations */

.Linner:
        /* ---- addr(ii-1) -> r9 ---- */
        lea     -1(%rcx), %r9
        add     $3, %r9
        imul    $56, %r9, %r9
        add     %rsi, %r9
        movsd   32(%r9), %xmm9         /* Q(ii-1, PRES) */
        movsd   8(%r9), %xmm10         /* Q(ii-1, VELX) */

        /* ---- addr(ii+1) -> r9 ---- */
        lea     1(%rcx), %r9
        add     $3, %r9
        imul    $56, %r9, %r9
        add     %rsi, %r9
        movsd   32(%r9), %xmm11        /* Q(ii+1, PRES) */
        movsd   8(%r9), %xmm12         /* Q(ii+1, VELX) */

        movapd  %xmm11, %xmm0
        subsd   %xmm9, %xmm0           /* xmm0 = dp */

        /* ---- addr(ii-2) -> r9 ---- */
        lea     -2(%rcx), %r9
        add     $3, %r9
        imul    $56, %r9, %r9
        add     %rsi, %r9
        movsd   32(%r9), %xmm13        /* Q(ii-2, PRES) */

        /* ---- addr(ii+2) -> r9 ---- */
        lea     2(%rcx), %r9
        add     $3, %r9
        imul    $56, %r9, %r9
        add     %rsi, %r9
        movsd   32(%r9), %xmm14        /* Q(ii+2, PRES) */

        movapd  %xmm14, %xmm1
        subsd   %xmm13, %xmm1          /* xmm1 = dp2 */

        /* ad = fabs(dp) */
        movapd  %xmm0, %xmm2
        andpd   abs_mask(%rip), %xmm2  /* xmm2 = ad */

        /* ad2 = fabs(dp2), clamped to > 1e-99 */
        movapd  %xmm1, %xmm3
        andpd   abs_mask(%rip), %xmm3
        maxsd   c_1e99(%rip), %xmm3    /* xmm3 = max(ad2, 1e-99) */

        /* beta = ad / ad2clamped */
        movapd  %xmm2, %xmm4
        divsd   %xmm3, %xmm4           /* xmm4 = beta */

        /* ---- addr(ii) -> r9 ---- */
        lea     3(%rcx), %r9
        imul    $56, %r9, %r9
        add     %rsi, %r9
        movsd   40(%r9), %xmm5         /* Q(ii, GAMC) */
        movsd   32(%r9), %xmm6         /* Q(ii, PRES) */
        mulsd   %xmm6, %xmm5           /* xmm5 = gamc*pres */

        /* z = ad / (gamc*pres) */
        movapd  %xmm2, %xmm6
        divsd   %xmm5, %xmm6           /* xmm6 = z */

        /* f = (0.85 - beta) / (0.85 - 0.75), clamped to [0,1] */
        movsd   c_085(%rip), %xmm7
        subsd   %xmm4, %xmm7           /* xmm7 = 0.85 - beta */
        movsd   c_085(%rip), %xmm2
        subsd   c_075(%rip), %xmm2     /* xmm2 = 0.85 - 0.75 */
        divsd   %xmm2, %xmm7           /* xmm7 = f */
        minsd   c_10(%rip), %xmm7
        maxsd   c_00(%rip), %xmm7      /* xmm7 = clamped f */

        /* if (Q(ii+1,VELX) < Q(ii-1,VELX))  i.e. xmm12 < xmm10 */
        comisd  %xmm10, %xmm12
        jnb     .Lflat_else

        /* fz = (0.75 - z) / (0.75 - 0.25), fz = min(fz, 1.0) */
        movsd   c_075(%rip), %xmm2
        subsd   %xmm6, %xmm2           /* xmm2 = 0.75 - z */
        movsd   c_075(%rip), %xmm3
        subsd   c_025(%rip), %xmm3     /* xmm3 = 0.75 - 0.25 */
        divsd   %xmm3, %xmm2           /* xmm2 = fz */
        minsd   c_10(%rip), %xmm2
        maxsd   %xmm2, %xmm7           /* f = max(f, fz) */
        jmp     .Lflat_fdone

.Lflat_else:
        movsd   c_10(%rip), %xmm7      /* f = 1.0 */

.Lflat_fdone:
        minsd   %xmm7, %xmm15          /* m = min(m, f) */

        inc     %rcx
        dec     %edi
        jnz     .Linner

        movsd   %xmm15, (%rdx, %rax, 8)
        inc     %rax
        jmp     .Louter

.Lend:
        ret
        .size spark_flattening, .-spark_flattening
