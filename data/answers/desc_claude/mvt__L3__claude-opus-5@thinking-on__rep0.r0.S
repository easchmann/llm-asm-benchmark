/* mvt: x1 += A*y_1 ; x2 += A^T*y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * Both products are computed in a single pass over A:
 * for each row i we accumulate the dot product A[i][*]*y_1[*] into x1[i]
 * while performing the axpy x2[*] += A[i][*]*y_2[i].
 * The column range is blocked so that the x2/y_1 working set stays in cache.
 */

    .text
    .globl  mvt
    .type   mvt, @function

#define BS 512                  /* column block size (in doubles) */

mvt:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r10              /* r10 = n                      */
    leaq    0(,%r10,8), %r12        /* r12 = row stride in bytes    */
    xorq    %r14, %r14              /* r14 = jb (block start)       */

/* ---------------- loop over column blocks ---------------- */
.Lblock:
    movq    %r14, %r15
    addq    $BS, %r15
    cmpq    %r10, %r15
    jbe     .Lhave_end
    movq    %r10, %r15              /* r15 = jend = min(jb+BS, n)   */
.Lhave_end:

    movq    %r15, %r13
    subq    %r14, %r13              /* len = jend - jb              */
    movq    %r13, %rdi
    andq    $-8, %r13
    addq    %r14, %r13              /* r13 = limit for 8-wide loop  */
    andq    $-4, %rdi
    addq    %r14, %rdi              /* rdi = limit for 4-wide step  */

    movq    %r9, %r11               /* r11 = &A[i*n]                */
    xorq    %rax, %rax              /* i = 0                        */

/* ---------------- loop over rows ---------------- */
.Li_loop:
    vbroadcastsd (%r8,%rax,8), %ymm3        /* y_2[i] broadcast     */
    vxorpd  %ymm0, %ymm0, %ymm0             /* acc0                 */
    vxorpd  %ymm4, %ymm4, %ymm4             /* acc1                 */

    movq    %r14, %rbx                      /* j = jb               */
    cmpq    %r13, %rbx
    jae     .L8_done

/* ---- 8 doubles per iteration ---- */
.L8_loop:
    vmovupd (%r11,%rbx,8), %ymm1
    vmovupd 32(%r11,%rbx,8), %ymm5

    vmulpd  (%rcx,%rbx,8), %ymm1, %ymm2     /* A*y_1                */
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  32(%rcx,%rbx,8), %ymm5, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    vmulpd  %ymm3, %ymm1, %ymm2             /* x2 += A^T*y_2        */
    vaddpd  (%rdx,%rbx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rbx,8)
    vmulpd  %ymm3, %ymm5, %ymm6
    vaddpd  32(%rdx,%rbx,8), %ymm6, %ymm6
    vmovupd %ymm6, 32(%rdx,%rbx,8)

    addq    $8, %rbx
    cmpq    %r13, %rbx
    jb      .L8_loop

.L8_done:
    vaddpd  %ymm4, %ymm0, %ymm0

/* ---- at most one 4-wide step ---- */
    cmpq    %rdi, %rbx
    jae     .L4_done
    vmovupd (%r11,%rbx,8), %ymm1
    vmulpd  (%rcx,%rbx,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm1, %ymm2
    vaddpd  (%rdx,%rbx,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rbx,8)
    addq    $4, %rbx
.L4_done:

/* ---- horizontal sum of the vector accumulator ---- */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

/* ---- scalar tail ---- */
    cmpq    %r15, %rbx
    jae     .Lrem_done
.Lrem_loop:
    vmovsd  (%r11,%rbx,8), %xmm1
    vmulsd  (%rcx,%rbx,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm1, %xmm2
    vaddsd  (%rdx,%rbx,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%rbx,8)
    incq    %rbx
    cmpq    %r15, %rbx
    jb      .Lrem_loop
.Lrem_done:

    vaddsd  (%rsi,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)

    addq    %r12, %r11                      /* next row of A        */
    incq    %rax
    cmpq    %r10, %rax
    jb      .Li_loop

    addq    $BS, %r14                       /* next column block    */
    cmpq    %r10, %r14
    jb      .Lblock

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
