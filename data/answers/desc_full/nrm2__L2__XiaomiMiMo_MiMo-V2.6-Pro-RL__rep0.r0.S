/*
 *  double nrm2(long n, const double *x);
 *
 *  Returns sqrt(sum_i x[i]*x[i]) for the n doubles starting at x
 *  (x may be arbitrarily aligned, n >= 1).
 *
 *  GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 *  Uses only SSE2 / AVX / AVX2 (plus VEX scalar ops).  Calls nothing.
 *
 *  Algorithm
 *  ---------
 *  Fast path: accumulate the sum of squares with a 2x unrolled AVX2 loop
 *  (2 * 4 doubles per iteration) plus a scalar tail, then take one scalar
 *  sqrt.  This computes the literal formula above.
 *
 *  Overflow path (rare): if the fast-path sum became +inf while the data
 *  may still be finite, the norm is recomputed scaled with
 *      m = max_i |x[i]|        result = m * sqrt( sum_i (x[i]/m)^2 )
 *  Since |x[i]/m| <= 1 no overflow can occur there.  If m == +inf some
 *  element is +-/inf and +inf is the right answer; if m == 0 every
 *  element is +-/0 and 0.0 is returned.
 *
 *  A NaN in the input makes the sum NaN, which is detected and returned
 *  as the NaN produced by sqrtsd, exactly like the naive formula.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        movq    %rsi, %r8               /* r8 = start of x (kept for re-pass) */
        testq   %rdi, %rdi
        jle     .Lzero_ret              /* defensive: n <= 0 -> 0.0 */

        /* ---- fast path: s = sum x[i]*x[i] ---- */
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        movq    %rdi, %rcx
        shrq    $3, %rcx                /* n / 8 */
        je      .Ladd_tail

.Ladd_loop:
        vmovupd (%rsi), %ymm2
        vmulpd  %ymm2, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%rsi), %ymm3
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        decq    %rcx
        jnz     .Ladd_loop

        /* horizontal reduction of the vector accumulators */
.Ladd_tail:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm5     /* xmm5 = vector part of the sum */

        /* scalar tail: n % 8 elements (also handles n < 8) */
        movq    %rdi, %rcx
        andq    $7, %rcx
        je      .Ladd_done
.Ladd_tail_loop:
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        addq    $8, %rsi
        decq    %rcx
        jnz     .Ladd_tail_loop

.Ladd_done:
        /* NaN input -> NaN sum -> return NaN; +inf sum -> try scaled path */
        vucomisd %xmm5, %xmm5
        jp      .Lsqrt_ret              /* unordered: NaN -> sqrt gives NaN */
        vucomisd .LC_inf(%rip), %xmm5
        je      .Lscaled                /* sum overflowed or an x[i] is +-inf */
.Lsqrt_ret:
        vsqrtsd %xmm5, %xmm5, %xmm0
        jmp     .Lepilogue

        /* ---- scaled path: m = max |x[i]| ---- */
.Lscaled:
        vmovapd .LC_abs(%rip), %ymm7
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        movq    %r8, %rsi
        movq    %rdi, %rcx
        shrq    $3, %rcx
        je      .Lmax_tail

.Lmax_loop:
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vandpd  %ymm7, %ymm2, %ymm2     /* |x| */
        vandpd  %ymm7, %ymm3, %ymm3
        vpmaxpd %ymm2, %ymm0, %ymm0
        vpmaxpd %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        decq    %rcx
        jnz     .Lmax_loop

.Lmax_tail:
        vpmaxpd %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vpmaxpd %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm4
        vpmaxpd %xmm4, %xmm0, %xmm0     /* low quadword = m */

        movq    %rdi, %rcx
        andq    $7, %rcx
        je      .Lmax_done
.Lmax_tail_loop:
        vmovsd  (%rsi), %xmm2
        vandpd  .LC_abs(%rip), %xmm2, %xmm2
        vmaxsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lmax_tail_loop

.Lmax_done:
        vmovapd %xmm0, %xmm6            /* xmm6 = m */
        vmovq   %xmm6, %rax
        testq   %rax, %rax
        jz      .Lzero_ret              /* all x[i] are +-0 (defensive) */
        movabs  $0x7ff0000000000000, %rdx
        cmpq    %rdx, %rax
        je      .Linf_ret               /* some x[i] is +-inf -> +inf */

        /* ---- s = sum (x[i]/m)^2 , ratios in [-1,1] => no overflow ---- */
        vbroadcastsd %xmm6, %ymm8
        vpxor   %ymm0, %ymm0, %ymm0
        vpxor   %ymm1, %ymm1, %ymm1
        movq    %r8, %rsi
        movq    %rdi, %rcx
        shrq    $3, %rcx
        je      .Lacc_tail

.Lacc_loop:
        vmovupd (%rsi), %ymm2
        vmovupd 32(%rsi), %ymm3
        vdivpd  %ymm8, %ymm2, %ymm2
        vdivpd  %ymm8, %ymm3, %ymm3
        vmulpd  %ymm2, %ymm2, %ymm2
        vmulpd  %ymm3, %ymm3, %ymm3
        vaddpd  %ymm2, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        decq    %rcx
        jnz     .Lacc_loop

.Lacc_tail:
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vpermilpd $1, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm5

        movq    %rdi, %rcx
        andq    $7, %rcx
        je      .Lacc_done
.Lacc_tail_loop:
        vmovsd  (%rsi), %xmm2
        vdivsd  %xmm6, %xmm2, %xmm2
        vmulsd  %xmm2, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        addq    $8, %rsi
        decq    %rcx
        jnz     .Lacc_tail_loop

.Lacc_done:
        /* result = m * sqrt(s),  s >= 1 so no further underflow */
        vsqrtsd %xmm5, %xmm5, %xmm5
        vmulsd  %xmm6, %xmm5, %xmm0
        jmp     .Lepilogue

        /* ---- common returns ---- */
.Lzero_ret:
        vpxor   %xmm0, %xmm0, %xmm0
        jmp     .Lepilogue

.Linf_ret:
        vmovsd  .LC_inf(%rip), %xmm0

.Lepilogue:
        vzeroupper                      /* keep legacy-SSE callers fast */
        ret
        .size   nrm2, .-nrm2

        .section        .rodata
        .align  32
.LC_abs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .align  8
.LC_inf:
        .quad   0x7ff0000000000000

        .section        .note.GNU-stack,"",@progbits
