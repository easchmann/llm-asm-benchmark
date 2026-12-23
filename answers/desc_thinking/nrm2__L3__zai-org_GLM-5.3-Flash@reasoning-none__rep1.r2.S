/*
 * double nrm2(long n, const double *x)
 *
 * Euclidean length of x: sqrt(sum_i x[i]^2).
 *
 * Like reference BLAS dnrm2, the squares are accumulated with a scale factor
 * m = max |x_i|, so neither the squares nor the sum overflow/underflow:
 *
 *     m   = max_i |x_i|
 *     ret = m * sqrt( sum_i (x_i / m)^2 )
 *
 * Two passes over the array: pass 1 computes m, pass 2 accumulates the
 * squared ratios.  Pass 2 MUST restart the pointer at x[0] with the full
 * element count, because pass 1 already advanced both to the end.
 *
 * If m is a normal double, the per-element division is hoisted into a single
 * reciprocal that is multiplied in (AVX2 broadcast).  If m is subnormal
 * (1/m would not be exact), every element is genuinely divided by m.
 *
 * Vectorized with AVX/AVX2 (4 doubles per ymm register, two independent
 * accumulators); leftover 1..3 elements use scalar AVX ops.
 *
 * ABI: System V AMD64 -- n in %rdi, x in %rsi, result in %xmm0.
 */

        .text
        .globl  nrm2
        .type   nrm2, @function
        .p2align 4
nrm2:
        endbr64
        test    %rdi, %rdi
        jle     .Lret_zero              /* defensive: n <= 0 -> 0.0          */

        cmp     $1, %rdi
        jne     .Lstart
        vmovsd  (%rsi), %xmm0           /* n == 1  ->  |x[0]|                */
        vandpd  .Labs_mask(%rip), %xmm0, %xmm0
        ret

.Lstart:
        mov     %rsi, %rdx              /* %rdx = running pointer            */
        mov     %rdi, %r8               /* %r8  = elements remaining         */

        vxorpd  %xmm3, %xmm3, %xmm3     /* scalar-tail max accumulator       */
        vxorpd  %ymm2, %ymm2, %ymm2     /* vector max accumulator A          */
        vxorpd  %ymm9, %ymm9, %ymm9     /* vector max accumulator B          */

/* ---------- pass 1: m = max |x_i| ------------------------------------- */
.Lmax8:
        cmp     $8, %r8
        jb      .Lmax4
        vmovupd (%rdx), %ymm0
        vmovupd 32(%rdx), %ymm1
        vandpd  .Labs_mask(%rip), %ymm0, %ymm0
        vandpd  .Labs_mask(%rip), %ymm1, %ymm1
        vmaxpd  %ymm0, %ymm2, %ymm2
        vmaxpd  %ymm1, %ymm9, %ymm9
        add     $64, %rdx
        sub     $8, %r8
        jmp     .Lmax8
.Lmax4:
        cmp     $4, %r8
        jb      .Lmaxtail
        vmovupd (%rdx), %ymm0
        vandpd  .Labs_mask(%rip), %ymm0, %ymm0
        vmaxpd  %ymm0, %ymm2, %ymm2
        add     $32, %rdx
        sub     $4, %r8
.Lmaxtail:
        test    %r8, %r8
        je      .Lmaxdone
.Lmax1:
        vmovsd  (%rdx), %xmm0
        vandpd  .Labs_mask(%rip), %xmm0, %xmm0
        vmaxsd  %xmm0, %xmm3, %xmm3
        add     $8, %rdx
        sub     $1, %r8
        jne     .Lmax1

.Lmaxdone:                              /* horizontal max across lanes       */
        vextractf128 $1, %ymm2, %xmm4
        vmaxpd  %xmm4, %xmm2, %xmm2
        vunpckhpd %xmm2, %xmm2, %xmm4
        vmaxsd  %xmm4, %xmm2, %xmm2     /* %xmm2 = max of ymm2 lanes         */
        vextractf128 $1, %ymm9, %xmm4
        vmaxpd  %xmm4, %xmm9, %xmm9
        vunpckhpd %xmm9, %xmm9, %xmm4
        vmaxsd  %xmm4, %xmm9, %xmm4     /* %xmm4 = max of ymm9 lanes         */
        vmaxsd  %xmm4, %xmm2, %xmm2
        vmaxsd  %xmm3, %xmm2, %xmm2     /* fold in scalar tail               */

        vptest  %xmm2, %xmm2            /* m == 0  ->  all elements are zero */
        je      .Lret_zero

/* ---------- pass 2: ssq = sum (x_i/m)^2 -------------------------------- */
        mov     %rsi, %rdx              /* FIX: pass 1 consumed the array;   */
        mov     %rdi, %r8               /*      restart at x[0], count = n   */

        vxorpd  %ymm0, %ymm0, %ymm0     /* sum accumulator A                 */
        vxorpd  %ymm1, %ymm1, %ymm1     /* sum accumulator B                 */
        vxorpd  %xmm7, %xmm7, %xmm7     /* scalar-tail sum                   */

        vcomisd .Lmin_normal(%rip), %xmm2
        jb      .Ldiv                   /* m subnormal -> use real divisions */

        vmovsd  .Lone(%rip), %xmm6
        vdivsd  %xmm2, %xmm6, %xmm6     /* r = 1 / m                         */
        vbroadcastsd %xmm6, %ymm6       /* r into every lane (AVX2)          */
.Lmul8:
        cmp     $8, %r8
        jb      .Lmul4
        vmovupd (%rdx), %ymm4
        vmovupd 32(%rdx), %ymm5
        vmulpd  %ymm6, %ymm4, %ymm4     /* x * r                             */
        vmulpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm4, %ymm4     /* squared                           */
        vmulpd  %ymm5, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        add     $64, %rdx
        sub     $8, %r8
        jmp     .Lmul8
.Lmul4:
        cmp     $4, %r8
        jb      .Lmultail
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $32, %rdx
        sub     $4, %r8
.Lmultail:
        test    %r8, %r8
        je      .Lreduce
.Lmul1:
        vmovsd  (%rdx), %xmm4
        vmulsd  %xmm6, %xmm4, %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        add     $8, %rdx
        sub     $1, %r8
        jne     .Lmul1
        jmp     .Lreduce

.Ldiv:                                  /* subnormal scale: divide by m      */
        vbroadcastsd %xmm2, %ymm6
.Ldiv8:
        cmp     $8, %r8
        jb      .Ldiv4
        vmovupd (%rdx), %ymm4
        vmovupd 32(%rdx), %ymm5
        vdivpd  %ymm6, %ymm4, %ymm4     /* x / m                             */
        vdivpd  %ymm6, %ymm5, %ymm5
        vmulpd  %ymm4, %ymm4, %ymm4
        vmulpd  %ymm5, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        add     $64, %rdx
        sub     $8, %r8
        jmp     .Ldiv8
.Ldiv4:
        cmp     $4, %r8
        jb      .Ldiv4tail
        vmovupd (%rdx), %ymm4
        vdivpd  %ymm6, %ymm4, %ymm4
        vmulpd  %ymm4, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $32, %rdx
        sub     $4, %r8
.Ldiv4tail:
        test    %r8, %r8
        je      .Lreduce
.Ldiv1:
        vmovsd  (%rdx), %xmm4
        vdivsd  %xmm2, %xmm4, %xmm4
        vmulsd  %xmm4, %xmm4, %xmm4
        vaddsd  %xmm4, %xmm7, %xmm7
        add     $8, %rdx
        sub     $1, %r8
        jne     .Ldiv1

.Lreduce:                               /* horizontal sum, sqrt, rescale     */
        vextractf128 $1, %ymm0, %xmm4
        vaddpd  %xmm4, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm5
        vaddsd  %xmm5, %xmm0, %xmm0
        vextractf128 $1, %ymm1, %xmm4
        vaddpd  %xmm4, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm5
        vaddsd  %xmm5, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        vaddsd  %xmm7, %xmm0, %xmm0

        vsqrtsd %xmm0, %xmm0, %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0     /* m * sqrt(ssq)                     */
        vzeroupper
        ret

.Lret_zero:
        vxorpd  %xmm0, %xmm0, %xmm0
        vzeroupper
        ret
        .size   nrm2, .-nrm2

/* ---------------------------------------------------------------------- */
        .section .rodata
        .p2align 5
.Labs_mask:
        .quad   0x7fffffffffffffff      /* clears sign bits (yields |x|)     */
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff      /* 32 bytes: usable for xmm and ymm  */
.Lmin_normal:
        .quad   0x0010000000000000      /* DBL_MIN = 2.2250738585072014e-308 */
.Lone:
        .quad   0x3ff0000000000000      /* 1.0                               */

        .section .note.GNU-stack,"",@progbits
