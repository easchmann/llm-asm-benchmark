/*
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU assembler (AT&T syntax), x86-64 System V.
 * Uses AVX (256-bit) for the 4-wide inner loop and SSE/AVX scalar ops
 * for the remainder columns.  No AVX-512, no external calls.
 */

    .text

/* DO_PASS src, dst : one Jacobi sweep computing dst[i][j] from src.
 * Clobbers: rax, rcx, rdx, rsi, r8-r11, xmm/ymm0-4.
 * Uses (preserved across passes): %rbx = n, %r15 = n*8 (row stride
 * bytes), %ymm5 = broadcast 0.2. */
.macro DO_PASS src, dst
    movq    %rbx, %rsi
    subq    $2, %rsi                /* number of interior rows   */
    leaq    (\src, %r15), %r9       /* r9  = src row 1           */
    leaq    (\dst, %r15), %r10      /* r10 = dst row 1           */
    movq    \src, %r11              /* r11 = src row 0 (up)      */
    leaq    (%r9, %r15), %rax       /* rax = src row 2 (down)    */
1:
    movq    %rbx, %rcx
    subq    $2, %rcx
    shrq    $2, %rcx                /* number of full 4-wide blocks */
    movq    %rbx, %rdx
    subq    $2, %rdx
    andq    $3, %rdx                /* scalar remainder count    */
    movq    $8, %r8                 /* byte offset of j = 1      */
    testq   %rcx, %rcx
    je      3f
2:                                  /* vector loop: j..j+3       */
    vmovupd (%r9,%r8), %ymm0         /* center                    */
    vmovupd -8(%r9,%r8), %ymm1       /* j-1 .. j+2                */
    vmovupd 8(%r9,%r8), %ymm2        /* j+1 .. j+4                */
    vmovupd (%r11,%r8), %ymm3        /* upper neighbor row        */
    vmovupd (%rax,%r8), %ymm4        /* lower neighbor row        */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0      /* * 0.2                     */
    vmovupd %ymm0, (%r10,%r8)
    addq    $32, %r8
    decq    %rcx
    jnz     2b
3:
    testq   %rdx, %rdx
    je      4f
3:                                  /* scalar loop for the remainder */
    vmovsd  (%r9,%r8), %xmm0         /* center                    */
    vmovsd  -8(%r9,%r8), %xmm1       /* left                      */
    vmovsd  8(%r9,%r8), %xmm2        /* right                     */
    vmovsd  (%r11,%r8), %xmm3        /* up                        */
    vmovsd  (%rax,%r8), %xmm4        /* down                      */
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0      /* * 0.2                     */
    vmovsd  %xmm0, (%r10,%r8)
    addq    $8, %r8
    decq    %rdx
    jnz     3b
4:
    /* advance to next row */
    movq    %r9, %r11               /* up row for next iteration */
    addq    %r15, %r9
    addq    %r15, %r10
    leaq    (%r9,%r15), %rax
    decq    %rsi
    jnz     1b
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
    .p2align 4
jacobi2d:
    /* prologue */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %rbx              /* n                         */
    movq    %rdi, %r14              /* tsteps                    */
    movq    %rdx, %r12              /* A                         */
    movq    %rcx, %r13              /* B                         */
    movq    %rbx, %r15
    shlq    $3, %r15                /* row stride in bytes = 8*n */

    vbroadcastsd LC0(%rip), %ymm5    /* ymm5 = 0.2 broadcast     */

.Ltime_loop:
    DO_PASS %r12, %r13              /* B[i][j] <- stencil of A   */
    DO_PASS %r13, %r12              /* A[i][j] <- stencil of B   */
    decq    %r14
    jnz     .Ltime_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
LC0:
    .double 0.2
