/* heat3d(long tsteps, long n, double *A, double *B)
 *
 * GNU assembler, AT&T syntax, x86-64 System V, AVX (no AVX-512, no FMA).
 *
 * Register usage:
 *   rbx  = tsteps countdown
 *   rbp  = plane stride in bytes f = 8*n*n
 *   r15  = row stride in bytes r = 8*n
 *   r13  = source base pointer of the current half-step
 *   r14  = destination base pointer of the current half-step
 *   r12  = dst - src byte difference (all stores go to src_ptr + r12)
 *   rdx  = m = n - 2 (interior count per dimension)
 *   r8   = i countdown, r9 = j countdown, rcx = k countdown
 *   r10  = pointer to centre element (k position) in source
 *   rdi  = ptr to (i+1, j, k), rax = ptr to (i-1, j, k)
 *   rsi  = ptr to (i, j+1, k), r11 = ptr to (i, j-1, k)
 *   ymm0 = broadcast constant 0.125
 *
 * Stack frame: 40 bytes, per-i base offset at 8(%rsp), running j
 * offset at 16(%rsp).  6 pushes + 40 = 88 bytes -> 16-byte aligned.
 */

    .text
    .globl heat3d
    .type heat3d, @function

/* Emit one full stencil sweep: for every interior (i,j,k), compute
 * dst(i,j,k) = 0.125*(src(i+1)-2*src(i,j,k)+src(i-1))
 *            + 0.125*(src(i,j+1)-2*src(i,j,k)+src(i,j-1))
 *            + 0.125*(src(i,j,k+1)-2*src(i,j,k)+src(i,j,k-1))
 *            + src(i,j,k)
 * Reads only r13 (src base), r12 (dst offset base addition), rbp, r15,
 * rdx and ymm0; all counters and offsets are re-initialised inside. */
.macro SWEEP
    /* per-i base byte offset for i=1: ((1*n+1)*n+1)*8 = f + r + 8 */
    leaq    8(%rbp,%r15), %rax
    movq    %rax, 8(%rsp)
    movq    %rdx, %r8                  /* i counter */
.Li\@:
    movq    8(%rsp), %rax
    movq    %rax, 16(%rsp)             /* reset running j offset */
    movq    %rdx, %r9                  /* j counter */
.Lj\@:
    movq    16(%rsp), %rcx
    leaq    (%r13,%rcx), %r10          /* centre at k = 1 */
    leaq    (%r10,%rbp), %rdi          /* (i+1, j, k) */
    leaq    (%r10,%r15), %rsi          /* (i, j+1, k) */
    movq    %r10, %rax
    subq    %rbp, %rax                 /* (i-1, j, k) */
    movq    %r10, %r11
    subq    %r15, %r11                 /* (i, j-1, k) */

    movq    %rdx, %rcx
    shrq    $2, %rcx                   /* floor(m/4) vector iterations */
    je      .Ltail\@
.Lv\@:
    vmovupd (%rdi), %ymm1              /* A(i+1) */
    vmovupd (%rsi), %ymm2              /* A(j+1) */
    vmovupd 8(%r10), %ymm3             /* A(k+1) */
    vmovupd -8(%r10), %ymm4             /* A(k-1) */
    vmovupd (%rax), %ymm5              /* A(i-1) */
    vmovupd (%r11), %ymm6              /* A(j-1) */
    vmovupd (%r10), %ymm8              /* centre c */
    vaddpd  %ymm8, %ymm8, %ymm7        /* exactly 2.0*c */
    vsubpd  %ymm7, %ymm1, %ymm1        /* A(i+1) - 2c */
    vaddpd  %ymm5, %ymm1, %ymm1        /* + A(i-1) */
    vmulpd  %ymm0, %ymm1, %ymm1        /* * 0.125 */
    vsubpd  %ymm7, %ymm2, %ymm2
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm8, %ymm1, %ymm1        /* + c */
    vmovupd %ymm1, (%r10,%r12)         /* dst = src_ptr + (dst - src) */
    addq    $32, %r10
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rax
    addq    $32, %r11
    decq    %rcx
    jne     .Lv\@
.Ltail\@:
    movq    %rdx, %rcx
    andq    $3, %rcx                   /* m mod 4 scalar iterations */
    je      .Lendk\@
.Lt\@:
    vmovsd  (%rdi), %xmm1              /* A(i+1) */
    vmovsd  (%rsi), %xmm2              /* A(j+1) */
    vmovsd  8(%r10), %xmm3             /* A(k+1) */
    vmovsd  -8(%r10), %xmm4             /* A(k-1) */
    vmovsd  (%rax), %xmm5              /* A(i-1) */
    vmovsd  (%r11), %xmm6              /* A(j-1) */
    vmovsd  (%r10), %xmm8              /* centre c */
    vaddsd  %xmm8, %xmm8, %xmm7        /* 2.0*c */
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vsubsd  %xmm7, %xmm2, %xmm2
    vaddsd  %xmm6, %xmm2, %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm8, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%r12)
    addq    $8, %r10
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rax
    addq    $8, %r11
    decq    %rcx
    jne     .Lt\@
.Lendk\@:
    addq    %r15, 16(%rsp)             /* advance j offset by row stride */
    decq    %r9
    jne     .Lj\@
    addq    %rbp, 8(%rsp)              /* advance i offset by plane stride */
    decq    %r8
    jne     .Li\@
.endm

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    movq    %rdi, %rbx                 /* tsteps */
    movq    %rdx, %r13                 /* src base = A */
    movq    %rcx, %r14                 /* dst base = B */
    movq    %r14, %r12
    subq    %r13, %r12                 /* r12 = B - A */
    leaq    -2(%rsi), %rdx             /* m = n - 2 */
    movq    %rsi, %r15
    shlq    $3, %r15                   /* r = 8n */
    movq    %r15, %rbp
    imulq   %rsi, %rbp                 /* f = 8n^2 */

    testq   %rdx, %rdx
    jle     .Ldone                     /* defensive: n <= 2, nothing to do */

    vbroadcastsd .LC0(%rip), %ymm0     /* ymm0 = 0.125 in all lanes */

.Ltsteps:
    SWEEP                               /* A -> B */
    xchgq   %r13, %r14
    movq    %r14, %r12
    subq    %r13, %r12                 /* recompute dst - src */
    SWEEP                               /* B -> A */
    xchgq   %r13, %r14                 /* restore original A/B roles */
    movq    %r14, %r12
    subq    %r13, %r12
    decq    %rbx
    jne     .Ltsteps

.Ldone:
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.LC0:
    .double 0.125                      /* 0x3FB0000000000000 */
