/* call-id: 924405
 *
 * void fwd_bwd_apply(const double *w, double *g, const double *M, long cols,
 *                    double *h, const double *z, long rows)
 *
 *   g = M * w        (g has rows elements)
 *   h = M^T * z      (h has cols elements)
 *
 * M is rows x cols, column-major:  M(i,j) = M[j*rows + i]
 *
 * Register map on entry (System V AMD64):
 *   rdi = w, rsi = g, rdx = M, rcx = cols, r8 = h, r9 = z, 16(%rbp) = rows
 *
 * Strategy: single pass over the columns of M.  For column j we
 *   (a) perform the AXPY  g += w[j] * M(:,j)
 *   (b) accumulate the dot product h[j] = M(:,j)^T z
 * Both use the same loaded column data, so M is streamed only once.
 */

        .text
        .globl  fwd_bwd_apply
        .type   fwd_bwd_apply,@function
        .align  16
fwd_bwd_apply:
        pushq   %rbp
        movq    %rsp, %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    16(%rbp), %r10          /* r10 = rows */

        /* ---- g[0..rows-1] = 0 ---------------------------------------- */
        vxorpd  %xmm1, %xmm1, %xmm1
        movq    %r10, %rax
        movq    %rsi, %rbx
.Lzero:
        vmovsd  %xmm1, (%rbx)
        addq    $8, %rbx
        decq    %rax
        jnz     .Lzero

        /* ---- loop over columns --------------------------------------- */
        movq    %rdx, %r11              /* r11 = &M(0,j), starts at column 0 */
        xorq    %r12, %r12              /* r12 = j                          */
        leaq    0(,%r10,8), %r13        /* r13 = rows*8  (column stride)    */

.Lcol:
        cmpq    %rcx, %r12
        jge     .Ldone

        vbroadcastsd (%rdi,%r12,8), %ymm0   /* ymm0 = w[j] in all lanes */
        vxorpd  %ymm1, %ymm1, %ymm1         /* dot accumulator 0        */
        vxorpd  %ymm2, %ymm2, %ymm2         /* dot accumulator 1        */

        movq    %r11, %rax              /* column pointer  */
        movq    %rsi, %rbx              /* g pointer       */
        movq    %r9,  %r14              /* z pointer       */
        movq    %r10, %r15              /* remaining rows  */

        subq    $8, %r15
        jb      .Ltail4

        .align  16
.L8:
        vmovupd (%rax), %ymm3
        vmovupd 32(%rax), %ymm4

        /* g += w[j] * col */
        vmulpd  %ymm0, %ymm3, %ymm5
        vmulpd  %ymm0, %ymm4, %ymm6
        vaddpd  (%rbx), %ymm5, %ymm5
        vaddpd  32(%rbx), %ymm6, %ymm6
        vmovupd %ymm5, (%rbx)
        vmovupd %ymm6, 32(%rbx)

        /* dot += col * z */
        vmulpd  (%r14), %ymm3, %ymm7
        vmulpd  32(%r14), %ymm4, %ymm8
        vaddpd  %ymm7, %ymm1, %ymm1
        vaddpd  %ymm8, %ymm2, %ymm2

        addq    $64, %rax
        addq    $64, %rbx
        addq    $64, %r14
        subq    $8, %r15
        jae     .L8

.Ltail4:
        addq    $8, %r15                /* r15 = remaining (0..7) */
        cmpq    $4, %r15
        jb      .Lhsum

        vmovupd (%rax), %ymm3
        vmulpd  %ymm0, %ymm3, %ymm5
        vaddpd  (%rbx), %ymm5, %ymm5
        vmovupd %ymm5, (%rbx)
        vmulpd  (%r14), %ymm3, %ymm7
        vaddpd  %ymm7, %ymm1, %ymm1

        addq    $32, %rax
        addq    $32, %rbx
        addq    $32, %r14
        subq    $4, %r15

.Lhsum:
        /* horizontal sum of ymm1+ymm2 -> xmm1 (scalar) */
        vaddpd  %ymm2, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vunpckhpd %xmm1, %xmm1, %xmm2
        vaddsd  %xmm2, %xmm1, %xmm1

        testq   %r15, %r15
        jz      .Lstore

        .align  16
.L1:
        vmovsd  (%rax), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm5
        vaddsd  (%rbx), %xmm5, %xmm5
        vmovsd  %xmm5, (%rbx)
        vmulsd  (%r14), %xmm3, %xmm7
        vaddsd  %xmm7, %xmm1, %xmm1
        addq    $8, %rax
        addq    $8, %rbx
        addq    $8, %r14
        decq    %r15
        jnz     .L1

.Lstore:
        vmovsd  %xmm1, (%r8,%r12,8)     /* h[j] */
        addq    %r13, %r11              /* next column */
        incq    %r12
        jmp     .Lcol

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   fwd_bwd_apply,.-fwd_bwd_apply
        .section .note.GNU-stack,"",@progbits
