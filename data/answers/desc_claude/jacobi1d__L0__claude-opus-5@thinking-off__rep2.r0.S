    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0;
 *   }
 *
 * Scratch: rax = i, r11 = loop bound, ymm0/ymm1 = accumulators,
 *          ymm3 = {3.0,3.0,3.0,3.0}, xmm4 = 3.0
 * Only caller-saved registers are used, so no prologue/epilogue is needed.
 */

/* One sweep: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0  for i = 1..n-2 */
    .macro  SWEEP   src, dst
        movq    $1, %rax                /* i = 1 */
        leaq    -4(%rsi), %r11
        cmpq    %r11, %rax              /* is there any 4-wide block? */
        jge     20f

        leaq    -8(%rsi), %r11          /* 8 doubles per iter while i < n-8 */
        cmpq    %r11, %rax
        jge     12f
10:     vmovupd -8(\src,%rax,8), %ymm0
        vmovupd 24(\src,%rax,8), %ymm1
        vaddpd    (\src,%rax,8), %ymm0, %ymm0
        vaddpd  32(\src,%rax,8), %ymm1, %ymm1
        vaddpd   8(\src,%rax,8), %ymm0, %ymm0
        vaddpd  40(\src,%rax,8), %ymm1, %ymm1
        vdivpd  %ymm3, %ymm0, %ymm0
        vdivpd  %ymm3, %ymm1, %ymm1
        vmovupd %ymm0,   (\dst,%rax,8)
        vmovupd %ymm1, 32(\dst,%rax,8)
        addq    $8, %rax
        cmpq    %r11, %rax
        jl      10b

12:     leaq    -4(%rsi), %r11          /* 4 doubles per iter while i < n-4 */
        cmpq    %r11, %rax
        jge     20f
15:     vmovupd -8(\src,%rax,8), %ymm0
        vaddpd    (\src,%rax,8), %ymm0, %ymm0
        vaddpd   8(\src,%rax,8), %ymm0, %ymm0
        vdivpd  %ymm3, %ymm0, %ymm0
        vmovupd %ymm0,   (\dst,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jl      15b

20:     leaq    -1(%rsi), %r11          /* scalar tail while i < n-1 */
        cmpq    %r11, %rax
        jge     30f
25:     vmovsd  -8(\src,%rax,8), %xmm0
        vaddsd    (\src,%rax,8), %xmm0, %xmm0
        vaddsd   8(\src,%rax,8), %xmm0, %xmm0
        vdivsd  %xmm4, %xmm0, %xmm0
        vmovsd  %xmm0,   (\dst,%rax,8)
        addq    $1, %rax
        cmpq    %r11, %rax
        jl      25b
30:
    .endm

jacobi1d:
        testq   %rdi, %rdi              /* tsteps <= 0 -> nothing to do */
        jle     .Lret
        cmpq    $3, %rsi                /* n < 3 -> no interior points */
        jl      .Lret

        vbroadcastsd .LC3(%rip), %ymm3  /* {3.0, 3.0, 3.0, 3.0} */
        vmovsd  .LC3(%rip), %xmm4       /* 3.0 */

.Louter:
        SWEEP   %rdx, %rcx              /* B <- stencil(A) */
        SWEEP   %rcx, %rdx              /* A <- stencil(B) */
        decq    %rdi
        jne     .Louter

        vzeroupper
.Lret:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .rodata
        .align  8
.LC3:   .double 3.0

        .section .note.GNU-stack,"",@progbits
