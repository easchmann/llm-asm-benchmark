/*
 * mm2(long ni, long nj, long nk, long nl,
 *     double alpha, double beta,
 *     double *tmp, const double *A, const double *B,
 *     const double *C, double *D)
 *
 *     tmp = alpha * A * B          (ni x nk) * (nk x nj) -> ni x nj
 *     D   = beta * D + tmp * C     (ni x nj) * (nj x nl) -> ni x nl
 *
 * All matrices are row major.
 *
 * SysV AMD64:  rdi = ni, rsi = nj, rdx = nk, rcx = nl,
 *              xmm0 = alpha, xmm1 = beta,
 *              r8 = tmp, r9 = A,
 *              8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D.
 *
 * Column micro kernels of 8 / 4 / 1 doubles are used.  Every result
 * element is accumulated in exactly the same k order as the C code and
 * no FP fusion is used, so the produced values are identical to the
 * reference implementation.
 *
 * Note: for vmulsd/vaddsd with a memory operand the memory operand must
 * be the FIRST (AT&T) operand, otherwise GAS reports "operand size
 * mismatch".
 */

        .text
        .p2align 4
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $24, %rsp            /* 0: alpha  8: beta  16: nk*8          */

        movq    80(%rsp), %rbx       /* B                                    */
        movq    88(%rsp), %rbp       /* C                                    */
        movq    96(%rsp), %r12       /* D                                    */

        vmovsd  %xmm0, 0(%rsp)
        vmovsd  %xmm1, 8(%rsp)
        vbroadcastsd 0(%rsp), %ymm12 /* alpha x 4                            */
        vbroadcastsd 8(%rsp), %ymm14 /* beta  x 4                            */

        movq    %rdi, %r14           /* i counter                            */
        movq    %rsi, %r15           /* nj                                   */
        leaq    (,%rsi,8), %rsi      /* nj*8                                 */
        leaq    (,%rcx,8), %r13      /* nl*8                                 */
        leaq    (,%rdx,8), %rax
        movq    %rax, 16(%rsp)       /* nk*8                                 */

/* =========================== i loop ==================================== */
.Li:
        movq    %rbx, %r10           /* B column pointer                     */
        movq    %r15, %rcx           /* columns left = nj                    */

/* ---- phase 1 : tmp[i][:] = alpha * A[i][:] * B ------------------------- */
.Lp1:
        cmpq    $8, %rcx
        jl      .Lp1_t4

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        movq    %r9, %rdi            /* A row walk pointer                   */
        movq    %r10, %r11           /* B walk pointer                       */
        movq    %rdx, %rax           /* k counter                            */
.Lp1_k8:
        vbroadcastsd (%rdi), %ymm3
        vmulpd  %ymm12, %ymm3, %ymm3 /* alpha * A[i,k]                       */
        vmovupd 0(%r11), %ymm4
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $8, %rdi
        addq    %rsi, %r11           /* next row of B                        */
        decq    %rax
        jnz     .Lp1_k8
        vmovupd %ymm0, 0(%r8)
        vmovupd %ymm1, 32(%r8)
        addq    $64, %r8
        addq    $64, %r10
        subq    $8, %rcx
        jmp     .Lp1

.Lp1_t4:
        cmpq    $4, %rcx
        jl      .Lp1_t1
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r9, %rdi
        movq    %r10, %r11
        movq    %rdx, %rax
.Lp1_k4:
        vbroadcastsd (%rdi), %ymm3
        vmulpd  %ymm12, %ymm3, %ymm3
        vmovupd (%r11), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $8, %rdi
        addq    %rsi, %r11
        decq    %rax
        jnz     .Lp1_k4
        vmovupd %ymm0, (%r8)
        addq    $32, %r8
        addq    $32, %r10
        subq    $4, %rcx

.Lp1_t1:
        testq   %rcx, %rcx
        jz      .Lp1_done
.Lp1_s:
        vxorpd  %xmm0, %xmm0, %xmm0
        movq    %r9, %rdi
        movq    %r10, %r11
        movq    %rdx, %rax
.Lp1_sk:
        vmulsd  (%rdi), %xmm12, %xmm3      /* alpha * A[i,k]                 */
        vmulsd  (%r11), %xmm3, %xmm3       /* (alpha * A) * B                */
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rdi
        addq    %rsi, %r11
        decq    %rax
        jnz     .Lp1_sk
        vmovsd  %xmm0, (%r8)
        addq    $8, %r8
        addq    $8, %r10
        decq    %rcx
        jnz     .Lp1_s
.Lp1_done:

/* ---- phase 2 : D[i][:] = beta*D[i][:] + tmp[i][:] * C ------------------ */
        subq    %rsi, %r8            /* back to the start of the tmp row     */
        movq    %rbp, %r10           /* C column pointer                     */
        movq    %r13, %rcx
        shrq    $3, %rcx             /* columns left = nl                    */

.Lp2:
        cmpq    $8, %rcx
        jl      .Lp2_t4
        vmovupd 0(%r12), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0 /* D * beta                            */
        vmovupd 32(%r12), %ymm1
        vmulpd  %ymm14, %ymm1, %ymm1
        movq    %r8, %rdi            /* tmp row walk pointer                 */
        movq    %r10, %r11           /* C walk pointer                       */
        movq    %r15, %rax           /* k counter = nj                       */
.Lp2_k8:
        vbroadcastsd (%rdi), %ymm3
        vmovupd 0(%r11), %ymm4
        vmovupd 32(%r11), %ymm5
        vmulpd  %ymm3, %ymm4, %ymm4
        vmulpd  %ymm3, %ymm5, %ymm5
        vaddpd  %ymm4, %ymm0, %ymm0
        vaddpd  %ymm5, %ymm1, %ymm1
        addq    $8, %rdi
        addq    %r13, %r11           /* next row of C                        */
        decq    %rax
        jnz     .Lp2_k8
        vmovupd %ymm0, 0(%r12)
        vmovupd %ymm1, 32(%r12)
        addq    $64, %r12
        addq    $64, %r10
        subq    $8, %rcx
        jmp     .Lp2

.Lp2_t4:
        cmpq    $4, %rcx
        jl      .Lp2_t1
        vmovupd (%r12), %ymm0
        vmulpd  %ymm14, %ymm0, %ymm0
        movq    %r8, %rdi
        movq    %r10, %r11
        movq    %r15, %rax
.Lp2_k4:
        vbroadcastsd (%rdi), %ymm3
        vmovupd (%r11), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        addq    $8, %rdi
        addq    %r13, %r11
        decq    %rax
        jnz     .Lp2_k4
        vmovupd %ymm0, (%r12)
        addq    $32, %r12
        addq    $32, %r10
        subq    $4, %rcx

.Lp2_t1:
        testq   %rcx, %rcx
        jz      .Lp2_done
.Lp2_s:
        vmulsd  (%r12), %xmm14, %xmm0       /* D * beta                       */
        movq    %r8, %rdi
        movq    %r10, %r11
        movq    %r15, %rax
.Lp2_sk:
        vmovsd  (%rdi), %xmm3
        vmulsd  (%r11), %xmm3, %xmm3        /* tmp * C                       */
        vaddsd  %xmm3, %xmm0, %xmm0
        addq    $8, %rdi
        addq    %r13, %r11
        decq    %rax
        jnz     .Lp2_sk
        vmovsd  %xmm0, (%r12)
        addq    $8, %r12
        addq    $8, %r10
        decq    %rcx
        jnz     .Lp2_s
.Lp2_done:

/* ---- next row of i ----------------------------------------------------- */
        addq    %rsi, %r8            /* next tmp row                         */
        addq    16(%rsp), %r9        /* next A row                           */
        decq    %r14
        jnz     .Li

        vzeroupper
        addq    $24, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
