/* =====================================================================
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * 3-D heat / diffusion stencil (7-point), two half-steps per time step:
 *     for each t:   B <- stencil(A) ;  A <- stencil(B)   (interior only)
 *
 * Element (i,j,k) of X is at X[((i*n)+j)*n + k].
 * Only elements with 1 <= i,j,k <= n-2 are written; boundaries untouched.
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * Uses AVX (256-bit) SIMD; the contiguous k direction is vectorized
 * (4 doubles per vector) with a scalar fixup for (n-2)%4 leftovers.
 * ===================================================================== */

    .macro PHASE SRC, DST
    /* One half step: interior of \DST gets stencil(\SRC).
     * Assumed on entry: %rsi = n-2, %rbx = 8*n*n, %rbp = 8*n,
     *                   %ymm7 = {0.125 x4}
     * Scratch used:     %rax, %r8..%r15, %ymm0-6, %ymm8
     * Stack slots:      (%rsp)   = \DST - \SRC
     *                   8(%rsp)  = si - icount*sj
     *                   16(%rsp) = exclusive-end sentinel for the i loop */

    /* rdiff = \DST - \SRC : to turn a source row pointer into dest */
    mov  \DST, %rax
    sub  \SRC, %rax
    mov  %rax, (%rsp)

    /* sentinel = \SRC + (icount+1)*si + sj   (exit test for the i loop) */
    lea  1(%rsi), %rax
    imul %rbx, %rax
    add  \SRC, %rax
    add  %rbp, %rax
    mov  %rax, 16(%rsp)

    /* per-i correction so %r15 lands on the (i+1, j=1) row start:
     * delta = si - icount*sj */
    mov  %rsi, %rax
    imul %rbp, %rax
    mov  %rbx, %r10
    sub  %rax, %r10
    mov  %r10, 8(%rsp)

    /* %r15 = source row (i=1, j=1) = \SRC + si + sj */
    mov  \SRC, %r15
    add  %rbx, %r15
    add  %rbp, %r15

.Liloop\@:
    mov  %rsi, %r12                 /* j counter = n-2          */
.Ljloop\@:
    lea  (%r15,%rbx), %r8           /* row (i+1, j)             */
    mov  %r15, %r9
    sub  %rbx, %r9                  /* row (i-1, j)             */
    lea  (%r15,%rbp), %r10          /* row (i, j+1)             */
    mov  %r15, %r11
    sub  %rbp, %r11                 /* row (i, j-1)             */
    mov  %r15, %r14
    add  (%rsp), %r14               /* destination row in \DST  */

    mov  %esi, %r13d
    shr  $2, %r13d                  /* full 4-element chunks    */
    mov  $1, %eax                   /* k index = 1              */
    test %r13, %r13
    jz   .Ltail\@

.Lkfull\@:
    vmovupd (%r15,%rax,8), %ymm0    /* c      = A(i,  j,  k  ) */
    vmovupd (%r8, %rax,8), %ymm1    /* a1     = A(i+1,j,  k  ) */
    vmovupd (%r9, %rax,8), %ymm2    /* a2     = A(i-1,j,  k  ) */
    vmovupd (%r10,%rax,8), %ymm3    /* a3     = A(i,  j+1,k  ) */
    vmovupd (%r11,%rax,8), %ymm4    /* a4     = A(i,  j-1,k  ) */
    vmovupd 8(%r15,%rax,8), %ymm5   /* a5     = A(i,  j,  k+1) */
    vmovupd -8(%r15,%rax,8), %ymm6  /* a6     = A(i,  j,  k-1) */
    vaddpd %ymm0, %ymm0, %ymm8      /* 2c                       */
    vsubpd %ymm8, %ymm1, %ymm1      /* a1 - 2c                  */
    vaddpd %ymm2, %ymm1, %ymm1      /*    + a2                  */
    vmulpd %ymm7, %ymm1, %ymm1      /*    * 0.125        -> t1  */
    vsubpd %ymm8, %ymm3, %ymm3      /* a3 - 2c                  */
    vaddpd %ymm4, %ymm3, %ymm3      /*    + a4                  */
    vmulpd %ymm7, %ymm3, %ymm3      /*    * 0.125        -> t2  */
    vsubpd %ymm8, %ymm5, %ymm5      /* a5 - 2c                  */
    vaddpd %ymm6, %ymm5, %ymm5      /*    + a6                  */
    vmulpd %ymm7, %ymm5, %ymm5      /*    * 0.125        -> t3  */
    vaddpd %ymm3, %ymm1, %ymm1      /* t1 + t2                  */
    vaddpd %ymm5, %ymm1, %ymm1      /*    + t3                  */
    vaddpd %ymm0, %ymm1, %ymm1      /*    + c                   */
    vmovupd %ymm1, (%r14,%rax,8)
    add  $4, %rax
    dec  %r13
    jnz  .Lkfull\@

.Ltail\@:
    /* leftover (n-2) % 4 elements: full-width vectors are still fully
     * inside the allocation (only vstores must be limited), so reuse the
     * same math and store just the valid lanes. */
    mov  %esi, %r13d
    and  $3, %r13d
    jz   .Lkdone\@
    vmovupd (%r15,%rax,8), %ymm0
    vmovupd (%r8, %rax,8), %ymm1
    vmovupd (%r9, %rax,8), %ymm2
    vmovupd (%r10,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmovupd 8(%r15,%rax,8), %ymm5
    vmovupd -8(%r15,%rax,8), %ymm6
    vaddpd %ymm0, %ymm0, %ymm8
    vsubpd %ymm8, %ymm1, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vmulpd %ymm7, %ymm1, %ymm1
    vsubpd %ymm8, %ymm3, %ymm3
    vaddpd %ymm4, %ymm3, %ymm3
    vmulpd %ymm7, %ymm3, %ymm3
    vsubpd %ymm8, %ymm5, %ymm5
    vaddpd %ymm6, %ymm5, %ymm5
    vmulpd %ymm7, %ymm5, %ymm5
    vaddpd %ymm3, %ymm1, %ymm1
    vaddpd %ymm5, %ymm1, %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    vmovsd %xmm1, (%r14,%rax,8)          /* k = 1 + 4*nf           */
    dec  %r13
    jz   .Lkdone\@
    vextractf128 $0, %ymm1, %xmm0
    vmovhpd %xmm0, 8(%r14,%rax,8)        /* high qword = k = 2+4*nf */
    dec  %r13
    jz   .Lkdone\@
    vextractf128 $1, %ymm1, %xmm0
    vmovsd %xmm0, 16(%r14,%rax,8)        /* k = 3 + 4*nf           */
.Lkdone\@:
    add  %rbp, %r15                 /* advance to next j row   */
    dec  %r12
    jnz  .Ljloop\@

    add  8(%rsp), %r15              /* move to row (i+1, j=1)  */
    cmp  %r15, 16(%rsp)
    jne  .Liloop\@
    .endm

    .text
    .globl heat3d
    .type  heat3d, @function
    .align 16
heat3d:
    /* %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B */
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $24, %rsp                  /* frame of 3 qwords, keeps rsp aligned */

    test %rdi, %rdi
    jz   .Ldone                     /* tsteps == 0: nothing to do */

    mov  %rsi, %rbx                 /* i-stride si = 8*n*n bytes   */
    imul %rbx, %rbx
    shl  $3, %rbx
    mov  %rsi, %rbp                 /* j-stride sj = 8*n bytes     */
    shl  $3, %rbp
    sub  $2, %rsi                   /* %rsi = n-2 (interior size)  */

    vbroadcastsd .LC125(%rip), %ymm7

.Ltloop:
    PHASE %rdx, %rcx                /* B = stencil(A) */
    PHASE %rcx, %rdx                /* A = stencil(B) */
    dec  %rdi
    jnz  .Ltloop

.Ldone:
    vzeroupper
    add  $24, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC125:
    .double 0.125
