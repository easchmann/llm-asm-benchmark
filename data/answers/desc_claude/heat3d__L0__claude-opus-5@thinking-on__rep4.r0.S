/* heat3d: 3-D 7-point Jacobi heat stencil, AVX implementation
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 * call-id: 294179
 */

        .section .rodata
        .align 16
.LC_two:
        .double 2.0
.LC_eighth:
        .double 0.125

        .text

/* ---------------------------------------------------------------------------
 * Register allocation (invariant inside a sweep):
 *   rbp : remaining timesteps
 *   rdx : A        rcx : B
 *   r8  : + n*8          (j stride, bytes)
 *   r15 : - n*8
 *   r9  : + n*n*8        (i stride, bytes)
 *   rax : - n*n*8
 *   r10 : m = n-2        (interior extent per dimension)
 *   r11 : i counter      rbx : j counter      r14 : k counter
 *   r12 : src row pointer (&src[i][j][1])
 *   r13 : dst row pointer (&dst[i][j][1])
 *   rsi : src cursor     rdi : dst cursor
 *   ymm0: 2.0 broadcast  ymm1: 0.125 broadcast
 * ------------------------------------------------------------------------- */

/* One 4-wide stencil evaluation at byte offset \off from rsi/rdi. */
        .macro VSTEN off, c, d, t1, t2, t3
        vmovupd \off(%rsi), \c                  /* c = A[i][j][k]        */
        vmulpd  %ymm0, \c, \d                   /* d = 2.0 * c           */

        vmovupd \off(%rsi,%r9), \t1             /* A[i+1][j][k]          */
        vsubpd  \d, \t1, \t1
        vaddpd  \off(%rsi,%rax), \t1, \t1       /* + A[i-1][j][k]        */
        vmulpd  %ymm1, \t1, \t1                 /* * 0.125               */

        vmovupd \off(%rsi,%r8), \t2             /* A[i][j+1][k]          */
        vsubpd  \d, \t2, \t2
        vaddpd  \off(%rsi,%r15), \t2, \t2       /* + A[i][j-1][k]        */
        vmulpd  %ymm1, \t2, \t2

        vmovupd \off+8(%rsi), \t3               /* A[i][j][k+1]          */
        vsubpd  \d, \t3, \t3
        vaddpd  \off-8(%rsi), \t3, \t3          /* + A[i][j][k-1]        */
        vmulpd  %ymm1, \t3, \t3

        vaddpd  \t2, \t1, \t1
        vaddpd  \t3, \t1, \t1
        vaddpd  \c,  \t1, \t1
        vmovupd \t1, \off(%rdi)
        .endm

/* Scalar (one element) stencil evaluation at offset 0 from rsi/rdi. */
        .macro SSTEN
        vmovsd  (%rsi), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm3

        vmovsd  (%rsi,%r9), %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vaddsd  (%rsi,%rax), %xmm4, %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4

        vmovsd  (%rsi,%r8), %xmm5
        vsubsd  %xmm3, %xmm5, %xmm5
        vaddsd  (%rsi,%r15), %xmm5, %xmm5
        vmulsd  %xmm1, %xmm5, %xmm5

        vmovsd  8(%rsi), %xmm6
        vsubsd  %xmm3, %xmm6, %xmm6
        vaddsd  -8(%rsi), %xmm6, %xmm6
        vmulsd  %xmm1, %xmm6, %xmm6

        vaddsd  %xmm5, %xmm4, %xmm4
        vaddsd  %xmm6, %xmm4, %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdi)
        .endm

/* Full sweep: dst[interior] = stencil(src).  \id makes labels unique. */
        .macro SWEEP s, d, id
        /* row pointer for (i=1, j=1, k=1): (n*n + n + 1)*8 bytes */
        leaq    (%r8,%r9), %rsi
        addq    $8, %rsi
        leaq    (\s,%rsi), %r12
        leaq    (\d,%rsi), %r13
        movq    %r10, %r11
.Li_loop\id:
        movq    %r10, %rbx
.Lj_loop\id:
        movq    %r12, %rsi
        movq    %r13, %rdi
        movq    %r10, %r14

        cmpq    $8, %r14
        jb      .Lk4\id
.Lk8_loop\id:
        VSTEN   0,  %ymm2, %ymm3, %ymm4,  %ymm5,  %ymm6
        VSTEN   32, %ymm7, %ymm8, %ymm9,  %ymm10, %ymm11
        addq    $64, %rsi
        addq    $64, %rdi
        subq    $8, %r14
        cmpq    $8, %r14
        jae     .Lk8_loop\id

.Lk4\id:
        cmpq    $4, %r14
        jb      .Lk_tail\id
        VSTEN   0,  %ymm2, %ymm3, %ymm4,  %ymm5,  %ymm6
        addq    $32, %rsi
        addq    $32, %rdi
        subq    $4, %r14

.Lk_tail\id:
        testq   %r14, %r14
        jz      .Lk_done\id
.Lk1_loop\id:
        SSTEN
        addq    $8, %rsi
        addq    $8, %rdi
        decq    %r14
        jnz     .Lk1_loop\id
.Lk_done\id:

        addq    %r8, %r12                       /* next j row */
        addq    %r8, %r13
        decq    %rbx
        jnz     .Lj_loop\id

        leaq    (%r12,%r8,2), %r12              /* skip the 2 boundary j rows */
        leaq    (%r13,%r8,2), %r13
        decq    %r11
        jnz     .Li_loop\id
        .endm

/* ------------------------------------------------------------------------- */

        .globl  heat3d
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbp                      /* tsteps */
        testq   %rbp, %rbp
        jle     .Lret
        cmpq    $3, %rsi                        /* no interior if n < 3 */
        jl      .Lret

        leaq    0(,%rsi,8), %r8                 /*  n*8        */
        movq    %rsi, %r9
        imulq   %r8, %r9                        /*  n*n*8      */
        leaq    -2(%rsi), %r10                  /*  m = n-2    */
        movq    %r9, %rax
        negq    %rax                            /* -n*n*8      */
        movq    %r8, %r15
        negq    %r15                            /* -n*8        */

        vbroadcastsd .LC_two(%rip), %ymm0
        vbroadcastsd .LC_eighth(%rip), %ymm1

.Lt_loop:
        SWEEP   %rdx, %rcx, 1                   /* B = stencil(A) */
        SWEEP   %rcx, %rdx, 2                   /* A = stencil(B) */
        decq    %rbp
        jnz     .Lt_loop

.Lret:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
