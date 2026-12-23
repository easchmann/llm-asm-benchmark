/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * D = alpha * A * B * C + beta * D
 *
 * All matrices are row-major; tmp (ni x nj) is scratch for alpha*A*B.
 *
 * System V arguments:
 *   rdi=ni  rsi=nj  rdx=nk  rcx=nl
 *   xmm0=alpha  xmm1=beta
 *   r8=tmp  r9=A   stack: 8(%rsp)=B  16(%rsp)=C  24(%rsp)=D
 */

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* six 8-byte pushes: B, C, D moved up by 48 bytes */
        movq    56(%rsp), %r10                  /* r10 = B */
        movq    64(%rsp), %r11                  /* r11 = C */
        movq    72(%rsp), %r12                  /* r12 = D */

        /* ymm0/ymm1 are never written, so xmm0/xmm1 stay alpha/beta */
        vbroadcastsd %xmm0, %ymm15              /* ymm15 = [alpha]*4 */
        vbroadcastsd %xmm1, %ymm14              /* ymm14 = [beta]*4  */

        movq    %r9, %r14                       /* r14 = row ptr in A  */
        movq    %r8, %r9                        /* r9  = tmp base      */
        movq    %r8, %r13                       /* r13 = row ptr in tmp*/
        movq    %rsi, %r8
        andq    $-4, %r8                        /* r8  = nj & ~3       */
        xorl    %ebx, %ebx                      /* i = 0               */

        /*
         * ================= Phase 1: tmp = alpha * A * B =================
         * for i: zero tmp row, then for k: s = alpha*A[i][k]; tmp[i][:] += s*B[k][:]
         * rsi=nj rdx=nk rcx=nl rdi=ni r10=B r9=tmp base
         * rbx=i r13=tmp row r14=A row r15=B row rbp=k rax=j r8=nj&~3
         */
.Lp1_i:
        cmpq    %rbx, %rdi                      /* i < ni ? */
        jle     .Lp1_end

        /* ---- tmp[i][*] = 0 (tmp contents are undefined) ---- */
        vxorpd  %ymm2, %ymm2, %ymm2
        xorq    %rax, %rax
.Lp1_zerov:
        cmpq    %rax, %r8
        jle     .Lp1_zeros
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lp1_zerov
.Lp1_zeros:
        cmpq    %rax, %rsi
        jle     .Lp1_zerodone
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lp1_zeros
.Lp1_zerodone:

        /* ---- k loop ---- */
        xorq    %rbp, %rbp                      /* k = 0 */
        movq    %r10, %r15                      /* B row pointer */
.Lp1_k:
        cmpq    %rbp, %rdx                      /* k < nk ? */
        jle     .Lp1_kend

        /* s = alpha * A[i][k], broadcast to ymm3 */
        vmovsd  (%r14,%rbp,8), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm3
        vbroadcastsd %xmm3, %ymm3

        xorq    %rax, %rax                      /* j = 0 */
.Lp1_jvec:
        cmpq    %rax, %r8                       /* j < nj & ~3 ? */
        jle     .Lp1_jscal
        vmovupd (%r15,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  (%r13,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lp1_jvec
.Lp1_jscal:
        cmpq    %rax, %rsi                      /* j < nj ? */
        jle     .Lp1_knext
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  (%r13,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r13,%rax,8)
        incq    %rax
        jmp     .Lp1_jscal
.Lp1_knext:
        leaq    (%r15,%rsi,8), %r15             /* B row += nj */
        incq    %rbp
        jmp     .Lp1_k
.Lp1_kend:
        leaq    (%r13,%rsi,8), %r13             /* tmp row += nj */
        leaq    (%r14,%rdx,8), %r14             /* A row += nk   */
        incq    %rbx
        jmp     .Lp1_i
.Lp1_end:

        /*
         * ================= Phase 2: D = beta*D + tmp*C =================
         * for i: D[i][:] *= beta; then for j: D[i][:] += tmp[i][j] * C[j][:]
         * rbx=i r13=tmp row r14=D row r15=C row rbp=j rax=l r8=nl&~3
         */
        xorl    %ebx, %ebx                      /* i = 0 */
        movq    %rcx, %r8
        andq    $-4, %r8                        /* r8 = nl & ~3 */
        movq    %r12, %r14                      /* D row pointer  */
        movq    %r9, %r13                       /* tmp row pointer*/

.Lp2_i:
        cmpq    %rbx, %rdi                      /* i < ni ? */
        jle     .Lp2_end

        /* ---- D[i][:] *= beta ---- */
        xorq    %rax, %rax
.Lp2_bvec:
        cmpq    %rax, %r8
        jle     .Lp2_bscal
        vmovupd (%r14,%rax,8), %ymm2
        vmulpd  %ymm14, %ymm2, %ymm2
        vmovupd %ymm2, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lp2_bvec
.Lp2_bscal:
        cmpq    %rax, %rcx
        jle     .Lp2_bdone
        vmovsd  (%r14,%rax,8), %xmm2
        vmulsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r14,%rax,8)
        incq    %rax
        jmp     .Lp2_bscal
.Lp2_bdone:

        /* ---- j loop: D[i][:] += tmp[i][j] * C[j][:] ---- */
        xorq    %rbp, %rbp                      /* j = 0 */
        movq    %r11, %r15                      /* C row pointer */
.Lp2_j:
        cmpq    %rbp, %rsi                      /* j < nj ? */
        jle     .Lp2_inext

        vmovsd  (%r13,%rbp,8), %xmm3            /* s = tmp[i][j] */
        vbroadcastsd %xmm3, %ymm3

        xorq    %rax, %rax                      /* l = 0 */
.Lp2_lvec:
        cmpq    %rax, %r8                       /* l < nl & ~3 ? */
        jle     .Lp2_lscal
        vmovupd (%r15,%rax,8), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  (%r14,%rax,8), %ymm4, %ymm4
        vmovupd %ymm4, (%r14,%rax,8)
        addq    $4, %rax
        jmp     .Lp2_lvec
.Lp2_lscal:
        cmpq    %rax, %rcx                      /* l < nl ? */
        jle     .Lp2_jnext
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  %xmm3, %xmm4, %xmm4
        vaddsd  (%r14,%rax,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%r14,%rax,8)
        incq    %rax
        jmp     .Lp2_lscal
.Lp2_jnext:
        leaq    (%r15,%rcx,8), %r15             /* C row += nl */
        incq    %rbp
        jmp     .Lp2_j
.Lp2_inext:
        leaq    (%r13,%rsi,8), %r13             /* tmp row += nj */
        leaq    (%r14,%rcx,8), %r14             /* D row += nl   */
        incq    %rbx
        jmp     .Lp2_i

.Lp2_end:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
