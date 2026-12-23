/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 *   x1[i] += sum_j A[i*n+j] * y_1[j]      (x1 += A   * y_1)
 *   x2[i] += sum_j A[j*n+i] * y_2[j]      (x2 += A^T * y_2)
 *
 * One pass over the rows of A:
 *   row j : x1[j] += dot(A[j,:], y_1)         (register accumulators)
 *           x2[:] += A[j,:] * y_2[j]          (in-place axpy sweep)
 *
 * Register map (System V AMD64):
 *   args: rdi=n rsi=x1 rdx=x2 rcx=y_1 r8=y_2 r9=A
 *   callee-saved: rbx=n  r12=y_1  r13=y_2(walk)  r14=x2
 *   scratch: rsi   x1 walk
 *            r9    A row walk (dot pass)
 *            r11   A row walk (axpy pass)
 *            rcx   y_1 walk          rdx  x2 walk
 *            r10   element counter   r8   row counter
 */
        .text
        .p2align 4
        .globl  mvt
        .type   mvt, @function
mvt:
        endbr64
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    %rdi, %rbx              /* n                       */
        movq    %rcx, %r12              /* y_1                     */
        movq    %r8,  %r13              /* y_2 walk pointer        */
        movq    %rdx, %r14              /* x_2                     */

        movq    %rbx, %r8               /* rows left               */
.Lrow:
        /* ---------------- x1[j] += A[j,:] . y_1 ---------------- */
        movq    %rbx, %r10              /* element counter = n     */
        movq    %r12, %rcx              /* y_1 walk                */
        movq    %r9,  %r11              /* row base for axpy pass  */
        vbroadcastsd (%r13), %ymm4      /* t = y_2[j] in all lanes */
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %xmm8, %xmm8, %xmm8     /* scalar remainder sum    */

.Ldot16:
        cmpq    $16, %r10
        jb      .Ldot4
        vmovupd (%r9),   %ymm5
        vmulpd  (%rcx),  %ymm5, %ymm5
        vaddpd  %ymm5,   %ymm0, %ymm0
        vmovupd 32(%r9),  %ymm6
        vmulpd  32(%rcx), %ymm6, %ymm6
        vaddpd  %ymm6,   %ymm1, %ymm1
        vmovupd 64(%r9),  %ymm7
        vmulpd  64(%rcx), %ymm7, %ymm7
        vaddpd  %ymm7,   %ymm2, %ymm2
        vmovupd 96(%r9),  %ymm5
        vmulpd  96(%rcx), %ymm5, %ymm5
        vaddpd  %ymm5,   %ymm3, %ymm3
        addq    $128, %r9
        addq    $128, %rcx
        subq    $16,  %r10
        jmp     .Ldot16

.Ldot4:
        cmpq    $4, %r10
        jb      .Ldots
        vmovupd (%r9),  %ymm5
        vmulpd  (%rcx), %ymm5, %ymm5
        vaddpd  %ymm5,  %ymm0, %ymm0
        addq    $32, %r9
        addq    $32, %rcx
        subq    $4,  %r10
        jmp     .Ldot4

.Ldots:
        testq   %r10, %r10
        je      .Ldotsum
.Ldots_loop:
        vmovsd  (%r9),  %xmm5
        vmulsd  (%rcx), %xmm5, %xmm5
        vaddsd  %xmm5,  %xmm8, %xmm8
        addq    $8, %r9
        addq    $8, %rcx
        decq    %r10
        jne     .Ldots_loop

.Ldotsum:                               /* horizontal sum + x1[j] update */
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0     /* total in every 64-bit lane   */
        vaddsd  %xmm8, %xmm0, %xmm0     /* scalar remainder             */
        vaddsd  (%rsi), %xmm0, %xmm1    /* add initial value of x1[j]   */
        vmovsd  %xmm1, (%rsi)
        addq    $8, %rsi

        /* ---------------- x2[:] += A[j,:] * y_2[j] ---------------- */
        movq    %r14, %rdx              /* x2 walk from base            */
        movq    %rbx, %r10

.Laxp16:
        cmpq    $16, %r10
        jb      .Laxp4
        vmovupd (%r11),  %ymm5
        vmulpd  %ymm4,   %ymm5, %ymm5
        vaddpd  (%rdx),  %ymm5, %ymm5
        vmovupd %ymm5,   (%rdx)
        vmovupd 32(%r11), %ymm6
        vmulpd  %ymm4,   %ymm6, %ymm6
        vaddpd  32(%rdx), %ymm6, %ymm6
        vmovupd %ymm6,   32(%rdx)
        vmovupd 64(%r11), %ymm5
        vmulpd  %ymm4,   %ymm5, %ymm5
        vaddpd  64(%rdx), %ymm5, %ymm5
        vmovupd %ymm5,   64(%rdx)
        vmovupd 96(%r11), %ymm6
        vmulpd  %ymm4,   %ymm6, %ymm6
        vaddpd  96(%rdx), %ymm6, %ymm6
        vmovupd %ymm6,   96(%rdx)
        addq    $128, %r11
        addq    $128, %rdx
        subq    $16,  %r10
        jmp     .Laxp16

.Laxp4:
        cmpq    $4, %r10
        jb      .Laxps
        vmovupd (%r11), %ymm5
        vmulpd  %ymm4,  %ymm5, %ymm5
        vaddpd  (%rdx), %ymm5, %ymm5
        vmovupd %ymm5,  (%rdx)
        addq    $32, %r11
        addq    $32, %rdx
        subq    $4,  %r10
        jmp     .Laxp4

.Laxps:
        testq   %r10, %r10
        je      .Laxpnext
.Laxps_loop:
        vmovsd  (%r11), %xmm5
        vmulsd  %xmm4,  %xmm5, %xmm5
        vaddsd  (%rdx), %xmm5, %xmm5
        vmovsd  %xmm5,  (%rdx)
        addq    $8, %r11
        addq    $8, %rdx
        decq    %r10
        jne     .Laxps_loop

.Laxpnext:
        addq    $8, %r13                /* next y_2 element */
        decq    %r8
        jne     .Lrow

        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
