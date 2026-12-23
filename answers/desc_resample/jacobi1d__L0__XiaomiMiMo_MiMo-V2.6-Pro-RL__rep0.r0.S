/*
 * jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64:  rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++)
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *
 * Notes
 *  - Elements 0 and n-1 of A and B are never written (boundaries).
 *  - Both sweeps are vectorised 4 doubles at a time (double unrolled),
 *    with a scalar epilogue for the (n-2) mod 4 remaining elements.
 *  - All accesses stay inside the arrays: for a vector chunk starting at
 *    index s the highest source index used is s+4, and with
 *    s = 1+4j, 4j+4 <= n-2  =>  s+4 <= n-1.  Likewise the scalar tail
 *    reads up to index n-1.
 *  - The sum is formed as (A[i-1] + A[i]) + A[i+1] and divided by 3.0,
 *    i.e. bit-exact IEEE behaviour of the C code (no reciprocal multiply).
 *
 * Register usage
 *   r12 = tsteps,  r13 = n,  r14 = A,  r15 = B,  ymm15/xmm15 = 3.0
 *   The SWEEP macro uses rax, r10, r11 as scratch and ymm0-5.
 */

/* ------------------------------------------------------------------ */
/* helper macro: one full sweep  src[i-1..i+1] -> dst[i], i=1..n-2     */
/* parameters must be registers holding src / dst base pointers        */
/* ------------------------------------------------------------------ */
        .macro  SWEEP src, dst

        leaq    -2(%r13), %r11          /* cnt = n - 2                 */
        movq    %r11, %r10
        shrq    $2, %r10                /* k   = cnt >> 2  (4-wide)    */
        andq    $3, %r11                /* tail= cnt & 3   (scalar)    */
        xorq    %rax, %rax              /* byte offset o (multiple 32) */

        testq   %r10, %r10
        jz      3f                      /* nothing to vectorise       */

        /* tie one 4-wide chunk first so the unrolled loop is even     */
        testb   $1, %r10b
        je      1f

        vmovupd         (\src,%rax),   %ymm0    /* src[i-1 .. i+2]    */
        vmovupd         8(\src,%rax),  %ymm1    /* src[i   .. i+3]    */
        vmovupd         16(\src,%rax), %ymm2    /* src[i+1 .. i+4]    */
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm2, %ymm0, %ymm0
        vdivpd          %ymm15, %ymm0, %ymm0    /* / 3.0              */
        vmovupd         %ymm0, 8(\dst,%rax)     /* dst[i .. i+3]      */
        addq            $32, %rax
        decq            %r10
        jz              3f

        .p2align 4
1:
        /* ---- main loop: 8 results per iteration -------------------- */
        vmovupd         (\src,%rax),   %ymm0
        vmovupd         8(\src,%rax),  %ymm1
        vmovupd         16(\src,%rax), %ymm2
        vaddpd          %ymm1, %ymm0, %ymm0
        vaddpd          %ymm2, %ymm0, %ymm0
        vdivpd          %ymm15, %ymm0, %ymm0
        vmovupd         %ymm0, 8(\dst,%rax)

        vmovupd         32(\src,%rax), %ymm3
        vmovupd         40(\src,%rax), %ymm4
        vmovupd         48(\src,%rax), %ymm5
        vaddpd          %ymm4, %ymm3, %ymm3
        vaddpd          %ymm5, %ymm3, %ymm3
        vdivpd          %ymm15, %ymm3, %ymm3
        vmovupd         %ymm3, 40(\dst,%rax)

        addq            $64, %rax
        subq            $2, %r10
        jnz             1b

3:
        /* ---- scalar tail: elements left over by the 4-wide loop ---- */
        testq           %r11, %r11
        jz              5f
4:
        vmovsd          (\src,%rax),   %xmm0    /* src[i-1]           */
        vaddsd          8(\src,%rax),  %xmm0, %xmm0
        vaddsd          16(\src,%rax), %xmm0, %xmm0
        vdivsd          %xmm15, %xmm0, %xmm0    /* / 3.0              */
        vmovsd          %xmm0, 8(\dst,%rax)     /* dst[i]             */
        addq            $8, %rax
        decq            %r11
        jnz             4b
5:
        .endm

/* ------------------------------------------------------------------ */

        .text
        .globl  jacobi1d
        .type   jacobi1d, @function
        .p2align 4
jacobi1d:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r12              /* tsteps                    */
        movq    %rsi, %r13              /* n                         */
        movq    %rdx, %r14              /* A                         */
        movq    %rcx, %r15              /* B                         */

        vbroadcastsd    .LC3(%rip), %ymm15      /* 3.0 in all lanes  */

        testq   %r12, %r12
        jle     .Ldone                  /* tsteps <= 0 guard         */

        .p2align 4
.Ltloop:
        SWEEP   %r14, %r15              /* A -> B                    */
        SWEEP   %r15, %r14              /* B -> A                    */

        decq    %r12
        jnz     .Ltloop

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align 8
.LC3:
        .double 3.0

        .section .note.GNU-stack,"",@progbits
