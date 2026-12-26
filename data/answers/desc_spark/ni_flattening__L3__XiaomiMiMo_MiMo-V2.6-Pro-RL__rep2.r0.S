/*
 * ni_flattening(long n, const double *q, double *flat)
 *
 * System V AMD64 ABI:  n = %rdi,  q = %rsi,  flat = %rdx
 *
 * Layout of q:  n+4 cells numbered -2 ... n+1, 7 doubles per cell
 *               [rho, vx, vy, vz, p, gamma, eps]
 *               value v of cell c is at  q[7*(c+2)+v]
 *
 *   ==>  byte offset of cell c inside q is  56*c + 8*(14+v)
 *        rho(i)  : 56*i + 112        vx(i)   : 56*i + 120
 *        p(i)    : 56*i + 144        gamma(i): 56*i + 152
 *
 *   With the running pointer r8 = q + 56*i  the fields of cell i and its
 *   neighbours are reached through constant displacements:
 *        p(i-2) : 32   p(i-1) : 88   p(i)   : 144
 *        p(i+1) : 200  p(i+2) : 256
 *        gamma(i) : 152      vx(i) : 120    vx(i+1) : 176
 *
 * Computation per cell i (0 <= i < n):
 *        d     = |p(i+1) - p(i-1)|
 *        den   = max(|p(i+2) - p(i-2)|, 1e-99)
 *        b     = d / den
 *        z     = d / (gamma(i) * p(i))
 *        if (vx(i+1) < vx(i)) {
 *            t1 = clamp01((0.85 - b) / 0.10)
 *            t2 = min((0.75 - z) / 0.50, 1)
 *            flat[i] = min(max(t1, t2), 1)
 *        } else {
 *            flat[i] = 1
 *        }
 */

        .section .note.GNU-stack,"",@progbits

        .section .rodata
        .align 8
.LC_one:
        .double 1.0
.LC_085:
        .double 0.85
.LC_01:
        .double 0.1
.LC_075:
        .double 0.75
.LC_05:
        .double 0.5
.LC_eps:
        .double 1e-99
        .align 16
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .text
        .globl  ni_flattening
        .p2align 4
        .type   ni_flattening, @function
ni_flattening:
        .cfi_startproc

        movq    %rsi, %r8              /* r8 = q + 56*i        */
        movq    %rdx, %r9              /* r9 = flat + 8*i      */
        movq    %rdi, %r11             /* r11 = n (counter)    */

        .p2align 4
.Lloop:
        /* ---- d2 = max(|p(i+2) - p(i-2)|, 1e-99) ------------------- */
        movsd   32(%r8), %xmm0         /* p(i-2)                    */
        movsd   256(%r8), %xmm1        /* p(i+2)                    */
        subsd   %xmm0, %xmm1           /* p(i+2) - p(i-2)           */
        andpd   .LC_abs(%rip), %xmm1   /* abs                       */
        maxsd   .LC_eps(%rip), %xmm1   /* divisors is never < 1e-99 */

        /* ---- d = |p(i+1) - p(i-1)| -------------------------------- */
        movsd   88(%r8), %xmm2         /* p(i-1)                    */
        movsd   200(%r8), %xmm3        /* p(i+1)                    */
        subsd   %xmm2, %xmm3           /* p(i+1) - p(i-1)           */
        andpd   .LC_abs(%rip), %xmm3   /* d                         */

        /* ---- b = d / d2 ------------------------------------------ */
        movsd   %xmm3, %xmm4           /* d (keep d in xmm3)        */
        divsd   %xmm1, %xmm4           /* b                         */

        /* ---- z = d / (gamma(i) * p(i)) --------------------------- */
        movsd   144(%r8), %xmm0        /* p(i)                      */
        movsd   152(%r8), %xmm1        /* gamma(i)                  */
        mulsd   %xmm0, %xmm1           /* gamma(i) * p(i)           */
        divsd   %xmm1, %xmm3           /* z                         */

        /* ---- t1 = clamp01((0.85 - b) / 0.10) --------------------- */
        movsd   .LC_085(%rip), %xmm5
        subsd   %xmm4, %xmm5           /* 0.85 - b                  */
        divsd   .LC_01(%rip), %xmm5    /* / 0.10                    */
        xorpd   %xmm0, %xmm0           /* 0.0                       */
        maxsd   %xmm0, %xmm5           /* >= 0                      */
        movsd   .LC_one(%rip), %xmm6   /* 1.0                       */
        minsd   %xmm6, %xmm5           /* <= 1                      */

        /* ---- t2 = min((0.75 - z) / 0.50, 1) ---------------------- */
        movsd   .LC_075(%rip), %xmm1
        subsd   %xmm3, %xmm1           /* 0.75 - z                  */
        divsd   .LC_05(%rip), %xmm1    /* / 0.50                    */
        minsd   %xmm6, %xmm1           /* capped at 1               */

        /* ---- r  = min(max(t1, t2), 1) ---------------------------- */
        maxsd   %xmm1, %xmm5
        minsd   %xmm6, %xmm5

        /* ---- select: r if vx(i+1) < vx(i), else 1 ---------------- */
        movsd   120(%r8), %xmm0        /* vx(i)                     */
        movsd   176(%r8), %xmm1        /* vx(i+1)                   */
        comisd  %xmm0, %xmm1           /* vx(i+1) ? vx(i)           */
        jb      .Luse_r                /* CF=1  <=>  vx(i+1)<vx(i)  */
        movsd   %xmm6, %xmm5           /* 1.0                       */
.Luse_r:
        movsd   %xmm5, (%r9)           /* flat[i]                   */

        addq    $56, %r8               /* next cell                 */
        addq    $8, %r9                /* next output               */
        decq    %r11
        jnz     .Lloop

        ret
        .cfi_endproc
        .size   ni_flattening, .-ni_flattening
