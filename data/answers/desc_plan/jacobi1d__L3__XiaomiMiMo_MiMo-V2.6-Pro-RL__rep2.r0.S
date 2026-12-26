/*
 * jacobi1d(tsteps, n, A, B)
 *
 *   Repeat tsteps times:
 *     B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *     A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 *   Boundary elements 0 and n-1 of both arrays are never written.
 *
 * System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B.
 * No function calls, no callee-saved registers, no stack usage.
 * AVX (256-bit packed doubles, 4 per vector) + scalar tail.
 * No FMA, no AVX-512.
 */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function

/* ------------------------------------------------------------------ *
 * jpass SRC, DST : one full sweep over the interior elements
 *   reads the array whose base is SRC, writes the array DST.
 *
 * \src / \dst are registers holding the two array bases.
 *
 * Register use inside the macro (all caller-saved):
 *   rax = loop counter (reloaded from r9 / r8 each time)
 *   r11 = read  pointer, whole elements: SRC base + 8 + 8*i
 *   r10 = write pointer, whole elements: DST base + 8 + 8*i
 *   r9  = vecCount  = (n-2) >> 2      (number of 4-element groups)
 *   r8  = tailCount = (n-2) & 3       (leftover elements)
 *   ymm3/xmm3 = broadcast 3.0
 * ------------------------------------------------------------------ */
        .macro  jpass src, dst

        movq    %r9, %rax               /* vector iteration count       */
        leaq    8(\src), %r11           /* p  -> src[i], i = 1          */
        leaq    8(\dst), %r10           /* q  -> dst[i], i = 1          */
        testq   %rax, %rax
        jz      2f                      /* no full 4-element group      */

1:      /* ---- vector loop: 4 outputs per iteration ---------------- */
        vmovupd -8(%r11), %ymm0         /* ymm0 = src[i-1 .. i+2]       */
        vmovupd  0(%r11), %ymm1         /* ymm1 = src[i   .. i+3]       */
        vaddpd  %ymm1, %ymm0, %ymm0     /* ymm0 = src[i-1..]+src[i..]   */
        vmovupd  8(%r11), %ymm2         /* ymm2 = src[i+1 .. i+4]       */
        vaddpd  %ymm2, %ymm0, %ymm0     /* ymm0 = (x+y)+z per lane      */
        vdivpd  %ymm3, %ymm0, %ymm0     /* / 3.0                        */
        vmovupd %ymm0, 0(%r10)          /* dst[i .. i+3]                */
        addq    $32, %r11
        addq    $32, %r10
        decq    %rax
        jnz     1b

2:      /* ---- scalar tail: 0..3 leftover elements ------------------ */
        movq    %r8, %rax
        testq   %rax, %rax
        jz      4f

3:      vmovsd  -8(%r11), %xmm0         /* src[i-1]                     */
        vmovsd   0(%r11), %xmm1         /* src[i]                       */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd   8(%r11), %xmm2         /* src[i+1]                     */
        vaddsd  %xmm2, %xmm0, %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0     /* / 3.0                        */
        vmovsd  %xmm0, 0(%r10)
        addq    $8, %r11
        addq    $8, %r10
        decq    %rax
        jnz     3b

4:
        .endm

/* ------------------------------------------------------------------ */

jacobi1d:
        /* guard: n <= 2  -> nothing to do (no interior element)        */
        cmpq    $2, %rsi
        jle     .Ldone
        /* guard: tsteps <= 0 -> nothing to do                          */
        testq   %rdi, %rdi
        jle     .Ldone

        /* m = n-2;  vecCount = m>>2;  tailCount = m&3                  */
        leaq    -2(%rsi), %r8           /* r8 = m = n-2                 */
        movq    %r8, %r9
        shrq    $2, %r9                 /* r9 = vecCount                */
        andq    $3, %r8                 /* r8 = tailCount               */

        /* ymm3 = |3.0|3.0|3.0|3.0|  (xmm3 holds 3.0 for the tail)      */
        vbroadcastsd .Lthree(%rip), %ymm3

.Ltstep:
        jpass   %rdx, %rcx              /* pass 1: read A, write B      */
        jpass   %rcx, %rdx              /* pass 2: read B, write A      */

        decq    %rdi                    /* tsteps--                     */
        jnz     .Ltstep

.Ldone:
        vzeroupper
        ret

        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.Lthree:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
