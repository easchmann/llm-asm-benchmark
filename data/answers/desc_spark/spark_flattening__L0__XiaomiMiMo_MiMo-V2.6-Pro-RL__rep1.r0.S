/* spark_flattening - x86-64, GNU as (AT&T), System V AMD64 ABI
 *
 *   void spark_flattening(long n, const double *q, double *flat);
 *
 * q holds cells -3 .. n+2, 7 doubles per cell, cell i, value v at q[7*(i+3)+v]
 *   v = DENS(0) VELX(1) VELY(2) VELZ(3) PRES(4) GAMC(5) RHOE(6)
 * flat[i] = min over ii = i-1..i+1 of f(ii)
 *
 * Cell size is 56 bytes.  For cp = q + 56*(k+3):
 *   velx(k+1)=cp+64  velx(k-1)=cp-48
 *   pres(k+1)=cp+88  pres(k-1)=cp-24  pres(k+2)=cp+144  pres(k-2)=cp-80
 *   gamma(k) =cp+40  pres(k)  =cp+32
 *
 * Because f(k) always lies in [0,1] and m is initialised to 1.0, any k with
 * f(k) == 1 can be skipped entirely, and f(k) == 0 terminates the cell early:
 *   - vx[k+1] >= vx[k-1]  (the C "else" sets f = 1.0)
 *   - beta = ad/(ad2 > 1e-99 ? ad2 : 1e-99) <= 0.75  (f clamps to 1.0)
 * These skips are exact; otherwise the arithmetic is performed in the same
 * order with the same rounding as the reference C code.
 */

        .text
        .p2align 4
        .globl  spark_flattening
        .type   spark_flattening, @function
spark_flattening:
        testq   %rdi, %rdi
        jle     .Lret

        movsd   .Labs(%rip), %xmm15          /* |x| mask in register */
        leaq    168(%rsi), %rsi              /* base of cell 0 = q + 56*3 */

        .p2align 4
.Li_loop:
        movsd   .Lone(%rip), %xmm7           /* m = 1.0 */
        leaq    -56(%rsi), %rax              /* cp = base of cell (i-1) */
        movl    $3, %ecx                     /* ii = i-1, i, i+1 */

        .p2align 4
.Lk_loop:
        movsd   64(%rax), %xmm2              /* Q(k+1, VELX) */
        ucomisd -48(%rax), %xmm2             /* compare with Q(k-1, VELX) */
        jb      .Lk_conv                     /* converging only if v1 < v0 */
                                            /* else f = 1.0, min unchanged */
.Lk_next:
        addq    $56, %rax                    /* next k */
        decl    %ecx
        jnz     .Lk_loop

.Li_store:
        movsd   %xmm7, (%rdx)                /* flat[i] = m */
        addq    $56, %rsi                    /* next cell */
        addq    $8, %rdx
        decq    %rdi
        jnz     .Li_loop
.Lret:
        ret

/* ---- f(k) for a converging cell -------------------------------- */
.Lk_conv:
        movsd   88(%rax), %xmm1              /* P[k+1] */
        movsd   -24(%rax), %xmm0             /* P[k-1] */
        subsd   %xmm0, %xmm1                 /* dp  */
        andpd   %xmm15, %xmm1                /* ad  = |dp| */
        movsd   144(%rax), %xmm3             /* P[k+2] */
        movsd   -80(%rax), %xmm2             /* P[k-2] */
        subsd   %xmm2, %xmm3                 /* dp2 */
        andpd   %xmm15, %xmm3                /* ad2 = |dp2| */
        maxsd   .Ltiny(%rip), %xmm3          /* den = max(ad2, 1e-99) */
        movapd  %xmm1, %xmm4
        divsd   %xmm3, %xmm4                 /* beta = ad / den */
        comisd  .L075(%rip), %xmm4
        jbe     .Lk_next                     /* beta <= 0.75  ==>  f = 1.0 */

        movsd   .L085(%rip), %xmm0
        subsd   %xmm4, %xmm0                 /* 0.85 - beta */
        divsd   .Ldelta(%rip), %xmm0         /* /(0.85-0.75) */
        minsd   .Lone(%rip), %xmm0
        maxsd   .Lzero(%rip), %xmm0          /* clamp f to [0,1] */

        movsd   40(%rax), %xmm3              /* gamma[k] */
        mulsd   32(%rax), %xmm3              /* gamma * pressure */
        divsd   %xmm3, %xmm1                 /* z = ad / (g*p) */
        movsd   .L075(%rip), %xmm3
        subsd   %xmm1, %xmm3                 /* 0.75 - z */
        addsd   %xmm3, %xmm3                 /* /(0.75-0.25) == *2 */
        minsd   .Lone(%rip), %xmm3
        maxsd   .Lzero(%rip), %xmm3          /* clamp fz to [0,1] */
        maxsd   %xmm3, %xmm0                 /* f = max(f, fz) */

        minsd   %xmm0, %xmm7                 /* m = min(m, f) */
        comisd  .Lzero(%rip), %xmm7
        jne     .Lk_next
        xorpd   %xmm7, %xmm7                 /* m == 0 -> result 0 */
        jmp     .Li_store

/* ---- constants -------------------------------------------------- */
        .section .rodata
        .p2align 4
.Labs:
        .quad   0x7FFFFFFFFFFFFFFF
.Lzero:
        .double 0.0
.Lone:
        .double 1.0
.L085:
        .double 0.85
.L075:
        .double 0.75
.Ldelta:
        .quad   0x3FB99999999999A0           /* exactly (0.85 - 0.75) */
.Ltiny:
        .double 1e-99

        .section .note.GNU-stack,"",@progbits
