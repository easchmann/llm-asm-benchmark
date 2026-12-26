/*
 * jacobi2d.S
 *
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * GNU as, AT&T syntax, x86-64 System V (Linux).
 * Uses AVX (256-bit doubles, 4 lanes per ymm) plus VEX-encoded scalar
 * double operations for the row tails.  No AVX-512, no function calls.
 *
 * One timestep:
 *   for 1 <= i,j <= n-2:
 *     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *   for 1 <= i,j <= n-2:
 *     A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *
 * Element (i,j) is at index i*n + j (row major).  Border rows/columns
 * are read but never written.  A and B do not overlap.
 */

    .text
    .balign 16
    .globl  jacobi2d
    .type   jacobi2d, @function

/*
 * JACOBI_PHASE src, dst
 *
 * One complete sweep over all interior points:
 *   dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
 *                      + src[i+1][j] + src[i-1][j])
 * src/dst are the base pointer registers (%rdx/%rcx in either order).
 *
 * Registers used by the sweep (base pointers %rdx/%rcx and %rsi = n and
 * %rdi = tsteps are read only and survive both phases of a timestep):
 *   %r14  row stride in bytes (8*n)     %r13  negative row stride
 *   %r12  number of 4-double blocks per interior row, (n-2)/4
 *   %rbp  interior rows remaining       %rbx &src[i][0]   %r15 &dst[i][0]
 *   %r9   column pointer in source row  %r8   in destination row
 *   %r11  loop counters                 %rax  address scratch
 *   %ymm0 0.2 broadcast (constant)      %ymm1/%ymm2 or %xmm1/%xmm2 scratch
 */
    .macro  JACOBI_PHASE src, dst
    movq    %rsi, %r14
    shlq    $3, %r14                /* stride = 8*n bytes                    */
    movq    %r14, %r13
    negq    %r13                    /* -stride, reaches the row above        */
    leaq    -2(%rsi), %r12
    shrq    $2, %r12                /* blocks = (n-2) / 4                    */
    leaq    -2(%rsi), %rbp          /* rows   = n-2                          */
    leaq    (\src,%r14,1), %rbx     /* rbx = &src[1][0]                      */
    leaq    (\dst,%r14,1), %r15     /* r15 = &dst[1][0]                      */

1:  leaq    8(%rbx), %r9            /* r9 = &src[i][1] (j = 1)               */
    leaq    8(%r15), %r8            /* r8 = &dst[i][1]                       */
    movq    %r12, %r11
    testq   %r11, %r11
    je      2f

    /* vector body: 4 interior columns at a time */
3:  vmovupd (%r9), %ymm1            /* center                                */
    vmovupd -8(%r9), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1     /* + left                                */
    vmovupd 8(%r9), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1     /* + right                               */
    leaq    (%r9,%r14,1), %rax
    vmovupd (%rax), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1     /* + one row below                       */
    leaq    (%r9,%r13,1), %rax
    vmovupd (%rax), %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1     /* + one row above                       */
    vmulpd  %ymm0, %ymm1, %ymm1     /* * 0.2                                 */
    vmovupd %ymm1, (%r8)
    addq    $32, %r9
    addq    $32, %r8
    decq    %r11
    jne     3b

    /* scalar tail: (n-2) mod 4 remaining columns, one at a time */
2:  leaq    -2(%rsi), %r11
    andl    $3, %r11d
    je      4f

5:  vmovsd  (%r9), %xmm1            /* center                                */
    vmovsd  -8(%r9), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     /* + left                                */
    vmovsd  8(%r9), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     /* + right                               */
    vmovsd  (%r9,%r14,1), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     /* + one row below                       */
    leaq    (%r9,%r13,1), %rax
    vmovsd  (%rax), %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1     /* + one row above                       */
    vmulsd  %xmm0, %xmm1, %xmm1     /* * 0.2                                 */
    vmovsd  %xmm1, (%r8)
    addq    $8, %r9
    addq    $8, %r8
    decq    %r11
    jne     5b

4:  addq    %r14, %rbx
    addq    %r14, %r15
    decq    %rbp
    jne     1b
    .endm

jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ymm0 = 0.2 in every lane, constant for the whole run */
    vbroadcastsd    .LC02(%rip), %ymm0

.Lstep:
    JACOBI_PHASE %rdx, %rcx        /* sweep 1: B = stencil(A) */
    JACOBI_PHASE %rcx, %rdx        /* sweep 2: A = stencil(B) */
    decq    %rdi
    jg      .Lstep                  /* repeat for all tsteps */

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .balign 8
.LC02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
