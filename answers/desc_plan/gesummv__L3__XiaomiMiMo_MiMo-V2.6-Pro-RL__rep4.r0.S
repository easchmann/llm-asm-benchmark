/* gesummv:  y[i] = alpha * sum_j A[i,j]*x[j] + beta * sum_j B[i,j]*x[j]
 *           tmp[i] = alpha * sum_j A[i,j]*x[j]   (scratch, not checked)
 * A,B are n*n row-major.  System V AMD64, leaf function, no stack frame.
 *
 * Args:  rdi = n, xmm0 = alpha, xmm1 = beta, rsi = A, rdx = B,
 *        rcx = tmp, r8 = x, r9 = y
 *
 * Register map (all caller-saved; no callee-saved register is touched,
 * therefore no prologue/epilogue is needed):
 *   xmm0/xmm1  alpha / beta                (never written)
 *   ymm2,ymm3  A accumulator (4-col block 0 and 1)
 *   ymm4,ymm5  B accumulator (4-col block 0 and 1)
 *   ymm6,ymm7  x loads                      ymm8,ymm9  A/B load temps
 *   xmm12,xmm13  reduction / tail temps     xmm14,xmm15  tail accumulators (A,B)
 *   r11 = 8*n  row stride of A and B (bytes)
 *   r10 = rows remaining
 *   rsi/rdx = start of current A / B row
 *   rcx/r9  = address of tmp[i] / y[i]
 *   r8      = base of x (never modified)
 *   rax     = 8*j  byte offset of the current column inside the row
 *   rdi     = scratch
 */

        .text
        .globl  gesummv
        .type   gesummv,@function
        .p2align 4
gesummv:
        leaq    (,%rdi,8),%r11          /* r11 = 8*n : row stride in bytes */
        movq    %rdi,%r10               /* r10 = number of rows           */
        testq   %r10,%r10
        jz      .Ldone

        .p2align 4
.Lrow:                                  /* ---- start of row i ---- */
        xorl    %eax,%eax               /* column byte offset = 0         */
        vxorpd  %ymm2,%ymm2,%ymm2       /* A accumulators                 */
        vxorpd  %ymm3,%ymm3,%ymm3
        vxorpd  %ymm4,%ymm4,%ymm4       /* B accumulators                 */
        vxorpd  %ymm5,%ymm5,%ymm5
        vxorpd  %ymm14,%ymm14,%ymm14    /* scalar tail accumulators (A,B) */
        vxorpd  %ymm15,%ymm15,%ymm15

        /* ---- 8-column AVX2 block:  run while rax + 64 <= 8n ---- */
        .p2align 4
.Lblk8:
        leaq    64(%rax),%rdi
        cmpq    %r11,%rdi
        ja      .Lblk8done
        vmovupd (%r8,%rax,1),%ymm6      /* x[j .. j+3]                    */
        vmovupd 32(%r8,%rax,1),%ymm7    /* x[j+4 .. j+7]                  */
        vmovupd (%rsi,%rax,1),%ymm8     /* A[i, j .. j+3]                 */
        vmovupd (%rdx,%rax,1),%ymm9     /* B[i, j .. j+3]                 */
        vmulpd  %ymm6,%ymm8,%ymm8
        vmulpd  %ymm6,%ymm9,%ymm9
        vaddpd  %ymm8,%ymm2,%ymm2
        vaddpd  %ymm9,%ymm4,%ymm4
        vmovupd 32(%rsi,%rax,1),%ymm8   /* A[i, j+4 .. j+7]               */
        vmovupd 32(%rdx,%rax,1),%ymm9   /* B[i, j+4 .. j+7]               */
        vmulpd  %ymm7,%ymm8,%ymm8
        vmulpd  %ymm7,%ymm9,%ymm9
        vaddpd  %ymm8,%ymm3,%ymm3
        vaddpd  %ymm9,%ymm5,%ymm5
        addq    $64,%rax
        jmp     .Lblk8
.Lblk8done:

        /* ---- single 4-column AVX2 step:  ran iff rax + 32 <= 8n ---- */
        leaq    32(%rax),%rdi
        cmpq    %r11,%rdi
        ja      .Lblk4done
        vmovupd (%r8,%rax,1),%ymm6
        vmovupd (%rsi,%rax,1),%ymm8
        vmovupd (%rdx,%rax,1),%ymm9
        vmulpd  %ymm6,%ymm8,%ymm8
        vmulpd  %ymm6,%ymm9,%ymm9
        vaddpd  %ymm8,%ymm2,%ymm2
        vaddpd  %ymm9,%ymm4,%ymm4
        addq    $32,%rax
.Lblk4done:

        /* ---- scalar tail: 0..3 remaining columns, one at a time ---- */
        .p2align 4
.Ltail:
        cmpq    %r11,%rax               /* all columns consumed?          */
        jae     .Lsum
        vmovsd  (%r8,%rax,1),%xmm13     /* x[j]                           */
        vmovsd  (%rsi,%rax,1),%xmm12    /* A[i,j]                         */
        vmulsd  %xmm13,%xmm12,%xmm12
        vaddsd  %xmm12,%xmm14,%xmm14
        vmovsd  (%rdx,%rax,1),%xmm12    /* B[i,j]                         */
        vmulsd  %xmm13,%xmm12,%xmm12
        vaddsd  %xmm12,%xmm15,%xmm15
        addq    $8,%rax
        jmp     .Ltail

        /* ---- finish row: reduce, scale, store tmp[i] and y[i] ---- */
.Lsum:
        vaddpd  %ymm3,%ymm2,%ymm2       /* merge the two A blocks         */
        vaddpd  %ymm5,%ymm4,%ymm4       /* merge the two B blocks         */

        vextractf128 $1,%ymm2,%xmm13    /* horizontal sum of ymm2         */
        vaddpd  %xmm2,%xmm13,%xmm13
        vshufpd $1,%xmm13,%xmm13,%xmm12
        vaddsd  %xmm12,%xmm13,%xmm13
        vaddsd  %xmm14,%xmm13,%xmm13    /* + scalar tail                  */
        vmulsd  %xmm0,%xmm13,%xmm13     /* alpha * (A row . x)            */
        vmovsd  %xmm13,(%rcx)           /* tmp[i]                         */

        vextractf128 $1,%ymm4,%xmm10    /* horizontal sum of ymm4         */
        vaddpd  %xmm4,%xmm10,%xmm10
        vshufpd $1,%xmm10,%xmm10,%xmm11
        vaddsd  %xmm11,%xmm10,%xmm10
        vaddsd  %xmm15,%xmm10,%xmm10    /* + scalar tail                  */
        vmulsd  %xmm1,%xmm10,%xmm10     /* beta * (B row . x)             */
        vaddsd  %xmm13,%xmm10,%xmm10    /* + alpha * (A row . x)          */
        vmovsd  %xmm10,(%r9)            /* y[i]                           */

        addq    %r11,%rsi               /* next A row                     */
        addq    %r11,%rdx               /* next B row                     */
        addq    $8,%rcx                 /* &tmp[i+1]                      */
        addq    $8,%r9                  /* &y[i+1]                        */
        decq    %r10
        jnz     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   gesummv,.-gesummv

        .section .note.GNU-stack,"",@progbits
