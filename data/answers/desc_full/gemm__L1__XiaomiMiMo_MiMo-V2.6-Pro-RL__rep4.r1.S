/* -------------------------------------------------------------------------
 * gemm(ni, nj, nk, alpha, beta, C, A, B)
 *
 *   C := beta*C + alpha*A*B          (all matrices row-major)
 *
 *   A : ni x nk      (element (i,k) at A[i*nk + k])
 *   B : nk x nj      (element (k,j) at B[k*nj + j])
 *   C : ni x nj      (element (i,j) at C[i*nj + j])
 *
 * x86-64, System V AMD64 ABI, GNU as (AT&T syntax).
 * SSE2 / AVX / AVX2 only (no AVX-512).  No calls to other functions.
 *
 * Layout:
 *   registers kept across the whole function
 *     r12 = nk                     r13 = 8*nk  (A row stride)
 *     r14 = 8*nj  (C, B stride)    r15 = rows left
 *     rbx = C (row block base)     rbp = A (row block base)    r9 = B
 *     ymm14 = alpha (broadcast)    ymm15 = beta  (broadcast)
 * -------------------------------------------------------------------------
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ---- arguments: rdi=ni rsi=nj rdx=nk xmm0=alpha xmm1=beta ---- */
        vbroadcastsd %xmm0, %ymm14          /* ymm14 = alpha               */
        vbroadcastsd %xmm1, %ymm15          /* ymm15 = beta                */

        movq    %rdx, %r12                  /* r12 = nk                    */
        movq    %rdx, %rax
        shlq    $3, %rax
        movq    %rax, %r13                  /* r13 = 8*nk  (A row stride)  */
        movq    %rsi, %rax
        shlq    $3, %rax
        movq    %rax, %r14                  /* r14 = 8*nj  (B / C stride)  */
        movq    %rcx, %rbx                  /* rbx = C                     */
        movq    %r8,  %rbp                  /* rbp = A                     */
        movq    %rdi, %r15                  /* r15 = ni (rows left)        */
        /* r9 = B stays as B base                                        */

        /* ============ Phase 1 :  C = beta * C ======================== */
        movq    %r15, %rax
        imulq   %r14, %rax                  /* rax = 8*ni*nj  (bytes of C) */
        leaq    (%rbx,%rax), %rax           /* rax = one past end of C     */
        movq    %rbx, %rcx                  /* rcx = walker                */
.Lbeta:
        leaq    32(%rcx), %rdx
        cmpq    %rax, %rdx
        ja      .Lbeta1
        vmovupd (%rcx), %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rcx)
        addq    $32, %rcx
        jmp     .Lbeta
.Lbeta1:
        cmpq    %rax, %rcx
        jae     .Lbeta_done
        vmovsd  (%rcx), %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        addq    $8, %rcx
        jmp     .Lbeta1
.Lbeta_done:

        /* ============ Phase 2 : blocked accumulation ================= */
        .p2align 4
.Lrow_loop:
        cmpq    $4, %r15
        jl      .Lrow_tail                  /* fewer than 4 rows left      */
        xorq    %rcx, %rcx                  /* column offset (bytes)       */
.Lcol_loop:
        leaq    64(%rcx), %rax
        cmpq    %r14, %rax
        ja      .Lcol_tail                  /* fewer than 8 columns left   */

        /* base addresses of the four C rows for this column chunk       */
        leaq    (%rbx,%rcx), %rax
        leaq    (%rax,%r14), %rdx
        leaq    (%rdx,%r14), %rsi
        leaq    (%rsi,%r14), %rdi

        vmovupd (%rax),   %ymm0
        vmovupd 32(%rax), %ymm1
        vmovupd (%rdx),   %ymm2
        vmovupd 32(%rdx), %ymm3
        vmovupd (%rsi),   %ymm4
        vmovupd 32(%rsi), %ymm5
        vmovupd (%rdi),   %ymm6
        vmovupd 32(%rdi), %ymm7

        /* A row pointers, B pointer for the chunk, k counter            */
        movq    %rbp,          %r8          /* A row 0                     */
        leaq    (%rbp,%r13),   %r10         /* A row 1                     */
        leaq    (%rbp,%r13,2), %r11         /* A row 2                     */
        leaq    (%r10,%r13,2), %rax         /* A row 3                     */
        leaq    (%r9,%rcx),    %rdx         /* B row 0 of this chunk       */
        movq    %r12,          %rdi         /* k counter                   */

        .p2align 4
.Lk_loop:
        vmovupd (%rdx),   %ymm8
        vmovupd 32(%rdx), %ymm9

        vbroadcastsd (%r8), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10          /* alpha * A[0][k]       */
        vmulpd  %ymm10, %ymm8,  %ymm11
        vaddpd  %ymm11, %ymm0,  %ymm0
        vmulpd  %ymm10, %ymm9,  %ymm11
        vaddpd  %ymm11, %ymm1,  %ymm1

        vbroadcastsd (%r10), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm10, %ymm8,  %ymm11
        vaddpd  %ymm11, %ymm2,  %ymm2
        vmulpd  %ymm10, %ymm9,  %ymm11
        vaddpd  %ymm11, %ymm3,  %ymm3

        vbroadcastsd (%r11), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm10, %ymm8,  %ymm11
        vaddpd  %ymm11, %ymm4,  %ymm4
        vmulpd  %ymm10, %ymm9,  %ymm11
        vaddpd  %ymm11, %ymm5,  %ymm5

        vbroadcastsd (%rax), %ymm10
        vmulpd  %ymm14, %ymm10, %ymm10
        vmulpd  %ymm10, %ymm8,  %ymm11
        vaddpd  %ymm11, %ymm6,  %ymm6
        vmulpd  %ymm10, %ymm9,  %ymm11
        vaddpd  %ymm11, %ymm7,  %ymm7

        addq    $8, %r8
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %rax
        addq    %r14, %rdx
        decq    %rdi
        jnz     .Lk_loop

        /* store the four rows back                                     */
        leaq    (%rbx,%rcx), %rax
        leaq    (%rax,%r14), %rdx
        leaq    (%rdx,%r14), %rsi
        leaq    (%rsi,%r14), %rdi
        vmovupd %ymm0, (%rax)
        vmovupd %ymm1, 32(%rax)
        vmovupd %ymm2, (%rdx)
        vmovupd %ymm3, 32(%rdx)
        vmovupd %ymm4, (%rsi)
        vmovupd %ymm5, 32(%rsi)
        vmovupd %ymm6, (%rdi)
        vmovupd %ymm7, 32(%rdi)

        addq    $64, %rcx
        jmp     .Lcol_loop

        .p2align 4
.Lcol_tail:
        /* remaining columns of this 4-row block (1 .. 7 of them)        */
        movq    %rbx, %rdi
        movq    %rbp, %rsi
        movq    $4,   %r8
.Lct_row:
        movq    %rcx, %r11
.Lct_col:
        cmpq    %r14, %r11
        jae     .Lct_next
        vmovsd  (%rdi,%r11), %xmm0
        movq    %rsi, %rdx
        leaq    (%r9,%r11), %rax
        movq    %r12, %r10
.Lct_k:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rdx
        addq    %r14, %rax
        decq    %r10
        jnz     .Lct_k
        vmovsd  %xmm0, (%rdi,%r11)
        addq    $8, %r11
        jmp     .Lct_col
.Lct_next:
        addq    %r14, %rdi
        addq    %r13, %rsi
        decq    %r8
        jnz     .Lct_row

        /* next 4-row block                                             */
        leaq    (%rbx,%r14,4), %rbx
        leaq    (%rbp,%r13,4), %rbp
        subq    $4, %r15
        jmp     .Lrow_loop

        .p2align 4
.Lrow_tail:
        /* at most three rows left: scalar implementation, all columns  */
        testq   %r15, %r15
        jz      .Ldone
        movq    %rbx, %rdi
        movq    %rbp, %rsi
        movq    %r15, %r8
        xorq    %rcx, %rcx
.Lrt_row:
        movq    %rcx, %r11
.Lrt_col:
        cmpq    %r14, %r11
        jae     .Lrt_next
        vmovsd  (%rdi,%r11), %xmm0
        movq    %rsi, %rdx
        leaq    (%r9,%r11), %rax
        movq    %r12, %r10
.Lrt_k:
        vmovsd  (%rax), %xmm1
        vmovsd  (%rdx), %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rdx
        addq    %r14, %rax
        decq    %r10
        jnz     .Lrt_k
        vmovsd  %xmm0, (%rdi,%r11)
        addq    $8, %r11
        jmp     .Lrt_col
.Lrt_next:
        addq    %r14, %rdi
        addq    %r13, %rsi
        decq    %r8
        jnz     .Lrt_row

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
