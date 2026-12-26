/* spark_flattening.S - x86-64 implementation using SSE2 scalar operations */
.section .rodata
.align 16
const_1e_99:   .double 1e-99
const_0_85:    .double 0.85
const_0_75:    .double 0.75
const_0_10:    .double 0.10
const_0_50:    .double 0.50
const_1_0:     .double 1.0
const_0_0:     .double 0.0
abs_mask:      .quad 0x7fffffffffffffff, 0x7fffffffffffffff  /* 16-byte absolute value mask */

.section .text
.globl spark_flattening
.type spark_flattening, @function
spark_flattening:
    /* Arguments:
     *   rdi = n (long)
     *   rsi = q (const double *)
     *   rdx = flat (double *)
     */
    testq   %rdi, %rdi
    jle     .Lreturn               /* n <= 0, nothing to do */

    /* Load constants into XMM registers */
    movsd   const_1e_99(%rip), %xmm8
    movsd   const_0_85(%rip),  %xmm9
    movsd   const_0_75(%rip),  %xmm10
    movsd   const_0_10(%rip),  %xmm11
    movsd   const_0_50(%rip),  %xmm12
    movsd   const_1_0(%rip),   %xmm13
    movsd   const_0_0(%rip),   %xmm14
    movapd  abs_mask(%rip),    %xmm15   /* load 16-byte mask */

    /* Precompute base pointers for p, u, gamma */
    /* p[k] = q[7*(k+3)+4] = q + 56*k + 200 */
    /* u[k] = q[7*(k+3)+1] = q + 56*k + 176 */
    /* g[k] = q[7*(k+3)+5] = q + 56*k + 208 */
    leaq    200(%rsi), %r8       /* p_base */
    leaq    176(%rsi), %r9       /* u_base */
    leaq    208(%rsi), %r10      /* gamma_base */

    xorq    %rcx, %rcx           /* i = 0 */

.Louter_loop:
    /* m = 1.0 */
    movapd  %xmm13, %xmm0

    /* Compute 56*i once */
    imulq   $56, %rcx, %rax      /* rax = 56*i */

    /* ========== j = i-1 ========== */
    leaq    -56(%rax), %r11      /* offset = 56*(i-1) */
    /* d1 = |p[j+1] - p[j-1]| */
    movsd   56(%r8,%r11), %xmm1      /* p[j+1] */
    movsd   -56(%r8,%r11), %xmm2     /* p[j-1] */
    subsd   %xmm2, %xmm1
    andpd   %xmm15, %xmm1            /* |d1| */
    movapd  %xmm1, %xmm3             /* save d1 */

    /* d2 = |p[j+2] - p[j-2]| */
    movsd   112(%r8,%r11), %xmm2     /* p[j+2] */
    movsd   -112(%r8,%r11), %xmm4    /* p[j-2] */
    subsd   %xmm4, %xmm2
    andpd   %xmm15, %xmm2            /* |d2| */

    /* beta = d1 / max(d2, 1e-99) */
    maxsd   %xmm8, %xmm2
    divsd   %xmm2, %xmm1             /* xmm1 = beta */

    /* z = d1 / (gamma[j] * p[j]) */
    movsd   (%r10,%r11), %xmm2       /* gamma[j] */
    movsd   (%r8,%r11), %xmm4        /* p[j] */
    mulsd   %xmm4, %xmm2
    divsd   %xmm2, %xmm3             /* xmm3 = z */

    /* f = max(0, min(1, (0.85 - beta) / 0.10)) */
    movsd   %xmm9, %xmm2             /* 0.85 */
    subsd   %xmm1, %xmm2
    divsd   %xmm11, %xmm2            /* (0.85 - beta)/0.10 */
    minsd   %xmm13, %xmm2            /* min(1, ...) */
    maxsd   %xmm14, %xmm2            /* max(0, ...) -> f */

    /* if u[j+1] < u[j-1] then f = max(f, min(1, (0.75 - z)/0.50)) else f = 1 */
    movsd   56(%r9,%r11), %xmm1      /* u[j+1] */
    movsd   -56(%r9,%r11), %xmm4     /* u[j-1] */
    ucomisd %xmm4, %xmm1
    jb      1f                       /* jump if u[j+1] < u[j-1] */
    movapd  %xmm13, %xmm2            /* f = 1.0 */
    jmp     2f
1:
    movsd   %xmm10, %xmm1            /* 0.75 */
    subsd   %xmm3, %xmm1             /* 0.75 - z */
    divsd   %xmm12, %xmm1            /* (0.75 - z)/0.50 */
    minsd   %xmm13, %xmm1            /* min(1, ...) */
    maxsd   %xmm2, %xmm1             /* max(f, ...) */
    movapd  %xmm1, %xmm2             /* f = new value */
2:
    minsd   %xmm2, %xmm0             /* m = min(m, f) */

    /* ========== j = i ========== */
    movq    %rax, %r11               /* offset = 56*i */
    movsd   56(%r8,%r11), %xmm1
    movsd   -56(%r8,%r11), %xmm2
    subsd   %xmm2, %xmm1
    andpd   %xmm15, %xmm1
    movapd  %xmm1, %xmm3

    movsd   112(%r8,%r11), %xmm2
    movsd   -112(%r8,%r11), %xmm4
    subsd   %xmm4, %xmm2
    andpd   %xmm15, %xmm2

    maxsd   %xmm8, %xmm2
    divsd   %xmm2, %xmm1
    movsd   (%r10,%r11), %xmm2
    movsd   (%r8,%r11), %xmm4
    mulsd   %xmm4, %xmm2
    divsd   %xmm2, %xmm3

    movsd   %xmm9, %xmm2
    subsd   %xmm1, %xmm2
    divsd   %xmm11, %xmm2
    minsd   %xmm13, %xmm2
    maxsd   %xmm14, %xmm2

    movsd   56(%r9,%r11), %xmm1
    movsd   -56(%r9,%r11), %xmm4
    ucomisd %xmm4, %xmm1
    jb      3f
    movapd  %xmm13, %xmm2
    jmp     4f
3:
    movsd   %xmm10, %xmm1
    subsd   %xmm3, %xmm1
    divsd   %xmm12, %xmm1
    minsd   %xmm13, %xmm1
    maxsd   %xmm2, %xmm1
    movapd  %xmm1, %xmm2
4:
    minsd   %xmm2, %xmm0

    /* ========== j = i+1 ========== */
    leaq    56(%rax), %r11           /* offset = 56*(i+1) */
    movsd   56(%r8,%r11), %xmm1
    movsd   -56(%r8,%r11), %xmm2
    subsd   %xmm2, %xmm1
    andpd   %xmm15, %xmm1
    movapd  %xmm1, %xmm3

    movsd   112(%r8,%r11), %xmm2
    movsd   -112(%r8,%r11), %xmm4
    subsd   %xmm4, %xmm2
    andpd   %xmm15, %xmm2

    maxsd   %xmm8, %xmm2
    divsd   %xmm2, %xmm1
    movsd   (%r10,%r11), %xmm2
    movsd   (%r8,%r11), %xmm4
    mulsd   %xmm4, %xmm2
    divsd   %xmm2, %xmm3

    movsd   %xmm9, %xmm2
    subsd   %xmm1, %xmm2
    divsd   %xmm11, %xmm2
    minsd   %xmm13, %xmm2
    maxsd   %xmm14, %xmm2

    movsd   56(%r9,%r11), %xmm1
    movsd   -56(%r9,%r11), %xmm4
    ucomisd %xmm4, %xmm1
    jb      5f
    movapd  %xmm13, %xmm2
    jmp     6f
5:
    movsd   %xmm10, %xmm1
    subsd   %xmm3, %xmm1
    divsd   %xmm12, %xmm1
    minsd   %xmm13, %xmm1
    maxsd   %xmm2, %xmm1
    movapd  %xmm1, %xmm2
6:
    minsd   %xmm2, %xmm0

    /* Store result */
    movsd   %xmm0, (%rdx,%rcx,8)

    /* Next i */
    incq    %rcx
    cmpq    %rcx, %rdi
    jne     .Louter_loop

.Lreturn:
    ret
.size spark_flattening, .-spark_flattening
