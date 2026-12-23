/* -------------------------------------------------------------------------
 * gemm(ni, nj, nk, alpha, beta, C, A, B)
 *
 *   C := beta * C + alpha * A * B                (all matrices row-major)
 *
 *   A : ni x nk        (element (i,k) at A[i*nk + k])
 *   B : nk x nj        (element (k,j) at B[k*nj + j])
 *   C : ni x nj        (element (i,j) at C[i*nj + j])
 *
 * Exact loop order as specified:
 *   for i:
 *     for j:        C[i][j]  = beta * C[i][j]
 *     for k, for j: C[i][j] += (alpha * A[i][k]) * B[k][j]
 *
 * x86-64, System V AMD64 ABI, GNU as (AT&T syntax), SSE2/AVX/AVX2 only.
 * No calls to other functions.
 * -------------------------------------------------------------------------
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        /* Arguments (System V AMD64):
           rdi = ni          rsi = nj          rdx = nk
           xmm0 = alpha      xmm1 = beta
           rcx = C           r8  = A           r9  = B                       */

        pushq   %r12
        pushq   %r13

        shlq    $3, %rsi            /* rsi = 8*nj: row stride in bytes       */
        movq    %rdx, %r12          /* r12 = nk (needed for every row)       */
        vmovapd %xmm0, %xmm7        /* xmm7 = alpha                          */
        vbroadcastsd %xmm1, %ymm6   /* ymm6 = beta x 4                       */

        testq   %rdi, %rdi          /* ni >= 1 is guaranteed, just be safe   */
        jle     .Ldone

        .p2align 4
.Lrow:
        /* ---------- row i : C[i][j] = beta * C[i][j] --------------------- */
        movq    %rcx, %rax          /* rax: walking pointer over the C row   */
        movq    %rsi, %r11          /* r11: bytes of the row left to do      */
.Lbeta32:
        cmpq    $32, %r11
        jb      .Lbeta_rest
        vmulpd  %ymm6, (%rax), %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $32, %r11
        jmp     .Lbeta32
.Lbeta_rest:                        /* 0 .. 3 remaining elements             */
        testq   %r11, %r11
        jz      .Lbeta_done
.Lbeta1:
        vmulsd  (%rax), %xmm6, %xmm0
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        subq    $8, %r11
        jnz     .Lbeta1
.Lbeta_done:

        /* ---------- row i : accumulate the nk products ------------------ */
        leaq    (%r8,%r12,8), %r13 /* r13 = end of the current A row         */
        movq    %r9, %r10          /* r10 = current row of B                 */
.Lk:
        cmpq    %r13, %r8
        jae     .Lrow_next         /* k loop finished                        */

        vmulsd  (%r8), %xmm7, %xmm0   /* xmm0 = alpha * A[i][k]             */
        addq    $8, %r8
        vbroadcastsd %xmm0, %ymm5     /* ymm5 = (alpha*A[i][k]) x 4         */

        movq    %rcx, %rax         /* rax: walking pointer over the C row    */
        movq    %r10, %rdx         /* rdx: walking pointer over the B row    */
        movq    %rsi, %r11         /* r11: bytes of the row left to do       */
.Lacc64:
        cmpq    $64, %r11
        jb      .Lacc32
        vmovupd (%rdx), %ymm1
        vmovupd 32(%rdx), %ymm2
        vmulpd  %ymm5, %ymm1, %ymm1          /* ymm1 = a * B[k][j]          */
        vmulpd  %ymm5, %ymm2, %ymm2          /* ymm2 = a * B[k][j]          */
        vaddpd  (%rax), %ymm1, %ymm0          /* ymm0 = C[i][j] + a*B[k][j]  */
        vaddpd  32(%rax), %ymm2, %ymm3
        vmovupd %ymm0, (%rax)
        vmovupd %ymm3, 32(%rax)
        addq    $64, %rax
        addq    $64, %rdx
        subq    $64, %r11
        jmp     .Lacc64
.Lacc32:
        cmpq    $32, %r11
        jb      .Lacc_rest
        vmovupd (%rdx), %ymm1
        vmulpd  %ymm5, %ymm1, %ymm1
        vaddpd  (%rax), %ymm1, %ymm0
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        addq    $32, %rdx
        subq    $32, %r11
.Lacc_rest:                        /* 0 .. 3 remaining elements              */
        testq   %r11, %r11
        jz      .Lk_next
.Lacc1:
        vmulsd  (%rdx), %xmm5, %xmm1          /* xmm1 = a * B[k][j]          */
        vaddsd  (%rax), %xmm1, %xmm0          /* xmm0 = C[i][j] + a*B[k][j]  */
        vmovsd  %xmm0, (%rax)
        addq    $8, %rax
        addq    $8, %rdx
        subq    $8, %r11
        jnz     .Lacc1
.Lk_next:
        addq    %rsi, %r10         /* next row of B                          */
        jmp     .Lk

.Lrow_next:
        addq    %rsi, %rcx         /* next row of C (A pointer follows along)*/
        decq    %rdi
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r13
        popq    %r12
        ret

        .size   gemm, .-gemm

        .section .note.GNU-stack,"",@progbits
