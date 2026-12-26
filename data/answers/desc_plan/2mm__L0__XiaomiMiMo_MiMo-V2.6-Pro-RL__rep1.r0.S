/* mm2.S
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   tmp = alpha * A * B          (ni x nk  *  nk x nj -> ni x nj)
 *   D   = beta * D + tmp * C     (ni x nl  += ni x nj * nj x nl)
 *
 * All matrices are row-major.  GNU as, AT&T syntax, x86-64 System V ABI.
 * Uses only SSE2/AVX/AVX2, no calls, no AVX-512.
 *
 * Arguments:
 *   ni=%rdi  nj=%rsi  nk=%rdx  nl=%rcx  alpha=%xmm0  beta=%xmm1
 *   tmp=%r8  A=%r9    B=8(%rsp)  C=16(%rsp)  D=24(%rsp)
 *
 * Register use inside the loops (all unaligned accesses):
 *   r12=ni  r13=nj  r14=nk  r15=nl  rbx=tmp (kept across the whole call)
 *   xmm4 = alpha (phase 1),  xmm5/ymm5 = beta (phase 2),
 *   ymm6 = all-zero vector,  ymm0 = broadcast of the current rank-1 scalar.
 */

        .text
        .globl  mm2
        .type   mm2, @function

/*---------------------------------------------------------------------------
 * AXPY c, src, dst :
 *   for (j = 0; j < c; j++) dst[j] += s * src[j];   s = all lanes of ymm0
 *   c, src, dst are quad registers; c is destroyed, src and dst are advanced
 *   by exactly c*8 bytes; clobbers %rdx and xmm1/ymm1.
 */
        .macro  AXPY c, src, dst
        movq    %\c, %rdx
        andq    $3, %rdx
        shrq    $2, %\c
        je      .Lax_rest\@
.Lax_vec\@:
        vmovupd ( %\src ), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  ( %\dst ), %ymm1, %ymm1
        vmovupd %ymm1, ( %\dst )
        addq    $32, %\src
        addq    $32, %\dst
        decq    %\c
        jne     .Lax_vec\@
.Lax_rest\@:
        testq   %rdx, %rdx
        je      .Lax_end\@
.Lax_scl\@:
        vmovsd  ( %\src ), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  ( %\dst ), %xmm1, %xmm1
        vmovsd  %xmm1, ( %\dst )
        addq    $8, %\src
        addq    $8, %\dst
        decq    %rdx
        jne     .Lax_scl\@
.Lax_end\@:
        .endm

/*---------------------------------------------------------------------------
 * ZERO c, dst :  for (j = 0; j < c; j++) dst[j] = 0.0;
 *   c destroyed, dst advanced by c*8; clobbers %rdx.  Uses ymm6/xmm6 = 0.0
 */
        .macro  ZERO c, dst
        movq    %\c, %rdx
        andq    $3, %rdx
        shrq    $2, %\c
        je      .Lz_rest\@
.Lz_vec\@:
        vmovupd %ymm6, ( %\dst )
        addq    $32, %\dst
        decq    %\c
        jne     .Lz_vec\@
.Lz_rest\@:
        testq   %rdx, %rdx
        je      .Lz_end\@
.Lz_scl\@:
        vmovsd  %xmm6, ( %\dst )
        addq    $8, %\dst
        decq    %rdx
        jne     .Lz_scl\@
.Lz_end\@:
        .endm

/*---------------------------------------------------------------------------
 * SCALE c, dst :  for (j = 0; j < c; j++) dst[j] = beta * dst[j];
 *   c destroyed, dst advanced by c*8; clobbers %rdx and xmm1/ymm1.
 *   beta lives in ymm5 (all lanes).
 */
        .macro  SCALE c, dst
        movq    %\c, %rdx
        andq    $3, %rdx
        shrq    $2, %\c
        je      .Lsc_rest\@
.Lsc_vec\@:
        vmovupd ( %\dst ), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        vmovupd %ymm1, ( %\dst )
        addq    $32, %\dst
        decq    %\c
        jne     .Lsc_vec\@
.Lsc_rest\@:
        testq   %rdx, %rdx
        je      .Lsc_end\@
.Lsc_scl\@:
        vmovsd  ( %\dst ), %xmm1
        vmulsd  %xmm5, %xmm1, %xmm1
        vmovsd  %xmm1, ( %\dst )
        addq    $8, %\dst
        decq    %rdx
        jne     .Lsc_scl\@
.Lsc_end\@:
        .endm

/*===========================================================================*/
mm2:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        /* 5 pushes -> stack args now at 48/56/64 (%rsp) */

        movq    %rdi, %r12              /* ni */
        movq    %rsi, %r13              /* nj */
        movq    %rdx, %r14              /* nk */
        movq    %rcx, %r15              /* nl */
        movq    %r8,  %rbx              /* tmp */
        vmovapd %xmm0, %xmm4            /* alpha */
        vmovapd %xmm1, %xmm5            /* beta */
        vxorpd  %ymm6, %ymm6, %ymm6     /* zero vector */

/*---------------------------------------------------------------------------
 * Phase 1 :  tmp = alpha * A * B      (i -> k -> j)
 */
        movq    48(%rsp), %r8           /* B base (frozen during phase 1) */
        movq    %r9, %rsi               /* walks A, +8 per k            */
        movq    %rbx, %rax              /* walks tmp rows, +nj*8 per i  */
        movq    %r12, %rdi              /* i counter */

.Li1:
        /*  tmp[i][*] = 0.0  */
        movq    %rax, %r11
        movq    %r13, %rcx
        ZERO    rcx, r11

        movq    %r8, %r10               /* B row walk (reset each i) */
        movq    %r14, %r9               /* k counter */

.Lk1:
        vmovsd  (%rsi), %xmm2           /* A[i][k]                          */
        vmulsd  %xmm4, %xmm2, %xmm2     /* s = alpha * A[i][k]              */
        vbroadcastsd %xmm2, %ymm0       /* broadcast s                      */

        movq    %rax, %r11              /* dst = tmp[i]                     */
        movq    %r13, %rcx              /* count = nj                       */
        AXPY    rcx, r10, r11           /* tmp[i][*] += s * B[k][*]         */

        addq    $8, %rsi                /* next k of A (row stride nk*8 for free) */
        decq    %r9
        jne     .Lk1

        leaq    (%rax, %r13, 8), %rax   /* next row of tmp                  */
        decq    %rdi
        jne     .Li1

/*---------------------------------------------------------------------------
 * Phase 2 :  D = beta * D + tmp * C   (i -> k -> j)
 */
        vbroadcastsd %xmm5, %ymm5       /* beta in all lanes                */
        movq    56(%rsp), %r8           /* C base (frozen during phase 2)   */
        movq    %rbx, %rsi              /* walks tmp, +8 per k              */
        movq    64(%rsp), %rax          /* walks D rows, +nl*8 per i        */
        movq    %r12, %rdi              /* i counter                        */

.Li2:
        /*  D[i][*] *= beta  */
        movq    %rax, %r11
        movq    %r15, %rcx
        SCALE   rcx, r11

        movq    %r8, %r10               /* C row walk (reset each i)        */
        movq    %r13, %r9               /* k counter = nj                   */

.Lk2:
        vmovsd  (%rsi), %xmm2           /* tmp[i][k]                        */
        vbroadcastsd %xmm2, %ymm0       /* broadcast s                      */

        movq    %rax, %r11              /* dst = D[i]                       */
        movq    %r15, %rcx              /* count = nl                       */
        AXPY    rcx, r10, r11           /* D[i][*] += tmp[i][k] * C[k][*]   */

        addq    $8, %rsi                /* next k of tmp row                */
        decq    %r9
        jne     .Lk2

        leaq    (%rax, %r15, 8), %rax   /* next row of D                    */
        decq    %rdi
        jne     .Li2

/*---------------------------------------------------------------------------
 * Epilogue
 */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   mm2, .-mm2

        .section .note.GNU-stack,"",@progbits
