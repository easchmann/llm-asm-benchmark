/*
 * trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *   B := alpha * A^T * B
 *
 * A is m x m unit lower triangular (row-major): A[k][i] is used only for
 * k > i, the diagonal is implicitly 1 and everything at/above it is ignored.
 * B is m x n, row-major, overwritten in place with the result.
 *
 * Result element: out(i,j) = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i]*B[k][j] )
 *
 * Rows are processed in increasing i so that every source row k > i is still
 * untouched when row i is written -> the in-place update is safe.
 *
 * System V args: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B.
 *
 * NOTE on the plan: the plan kept alpha in ymm6 and reused xmm0 in the scalar
 * tail.  That is a bug (writing ymm0 in the vector path destroys xmm0), so the
 * alpha broadcast lives in ymm7 and the scalar tail uses its low lane xmm7.
 * ymm0..ymm5 are the only other vector registers touched.
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        /* guard against degenerate sizes (outside the stated contract) */
        testq   %rdi, %rdi
        jle     .Ldone
        testq   %rsi, %rsi
        jle     .Ldone

        movq    %rdi, %r8               /* r8  = 8*m: stride of an A column  */
        shlq    $3, %r8
        movq    %rsi, %r9               /* r9  = 8*n: stride of a  B row     */
        shlq    $3, %r9

        movq    %rsi, %r12              /* r12 = n (recomputes block counts) */
        movq    %rcx, %rbx              /* rbx = Pi = &B[i][j]               */
        leaq    (%rdx,%r8,1), %r13      /* r13 = &A[i+1][i] = A + 8*m        */
        leaq    -1(%rdi), %r14          /* r14 = kcnt = m-1-i                */

        vbroadcastsd %xmm0, %ymm7       /* alpha in all 4 lanes (AVX2 form)  */

        .p2align 4
.Lrow:
        /* ---------- 16-column blocks: cnt16 = n >> 4 ---------- */
        movq    %r12, %rsi
        shrq    $4, %rsi
        jz      .Lc4
        .p2align 4
.L16:
        vmovupd     0(%rbx), %ymm0
        vmovupd     32(%rbx), %ymm1
        vmovupd     64(%rbx), %ymm2
        vmovupd     96(%rbx), %ymm3

        movq        %r13, %rcx              /* pA = &A[i+1][i]               */
        leaq        (%rbx,%r9,1), %rax      /* pB = &B[i+1][j]               */
        movq        %r14, %r11
        testq       %r11, %r11
        jz          .L16done
        .p2align 4
.L16k:
        vbroadcastsd (%rcx), %ymm4          /* a = A[k][i]                   */
        vmovupd     0(%rax), %ymm5
        vmulpd      %ymm5, %ymm4, %ymm5
        vaddpd      %ymm5, %ymm0, %ymm0
        vmovupd     32(%rax), %ymm5
        vmulpd      %ymm5, %ymm4, %ymm5
        vaddpd      %ymm5, %ymm1, %ymm1
        vmovupd     64(%rax), %ymm5
        vmulpd      %ymm5, %ymm4, %ymm5
        vaddpd      %ymm5, %ymm2, %ymm2
        vmovupd     96(%rax), %ymm5
        vmulpd      %ymm5, %ymm4, %ymm5
        vaddpd      %ymm5, %ymm3, %ymm3
        addq        %r8, %rcx               /* next A row                    */
        addq        %r9, %rax               /* next B row                    */
        decq        %r11
        jnz         .L16k
.L16done:
        vmulpd      %ymm7, %ymm0, %ymm0     /* * alpha                       */
        vmulpd      %ymm7, %ymm1, %ymm1
        vmulpd      %ymm7, %ymm2, %ymm2
        vmulpd      %ymm7, %ymm3, %ymm3
        vmovupd     %ymm0, 0(%rbx)
        vmovupd     %ymm1, 32(%rbx)
        vmovupd     %ymm2, 64(%rbx)
        vmovupd     %ymm3, 96(%rbx)
        addq        $128, %rbx
        decq        %rsi
        jnz         .L16

        /* ---------- 4-column blocks: cnt4 = (n & 15) >> 2 ---------- */
.Lc4:
        movq        %r12, %rsi
        andq        $15, %rsi
        shrq        $2, %rsi
        jz          .Lc1
        .p2align 4
.L4:
        vmovupd     0(%rbx), %ymm0
        movq        %r13, %rcx
        leaq        (%rbx,%r9,1), %rax
        movq        %r14, %r11
        testq       %r11, %r11
        jz          .L4done
        .p2align 4
.L4k:
        vbroadcastsd (%rcx), %ymm4
        vmovupd     0(%rax), %ymm5
        vmulpd      %ymm5, %ymm4, %ymm5
        vaddpd      %ymm5, %ymm0, %ymm0
        addq        %r8, %rcx
        addq        %r9, %rax
        decq        %r11
        jnz         .L4k
.L4done:
        vmulpd      %ymm7, %ymm0, %ymm0
        vmovupd     %ymm0, 0(%rbx)
        addq        $32, %rbx
        decq        %rsi
        jnz         .L4

        /* ---------- scalar tail: cnt1 = n & 3 ---------- */
.Lc1:
        movq        %r12, %rsi
        andq        $3, %rsi
        jz          .Lrowend
        .p2align 4
.L1:
        movsd       (%rbx), %xmm1
        movq        %r13, %rcx
        leaq        (%rbx,%r9,1), %rax
        movq        %r14, %r11
        testq       %r11, %r11
        jz          .L1done
        .p2align 4
.L1k:
        movsd       (%rcx), %xmm2
        mulsd       (%rax), %xmm2
        addsd       %xmm2, %xmm1
        addq        %r8, %rcx
        addq        %r9, %rax
        decq        %r11
        jnz         .L1k
.L1done:
        mulsd       %xmm7, %xmm1            /* alpha lives in xmm7's low lane */
        movsd       %xmm1, (%rbx)
        addq        $8, %rbx
        decq        %rsi
        jnz         .L1

        /* ---------- next output row ---------- */
.Lrowend:
        leaq        8(%r13,%r8,1), %r13     /* Ac0 += 8*(m+1): &A[i+2][i+1]   */
        decq        %r14                    /* kcnt = m-1-(i+1)               */
        decq        %rdi                    /* one more row done              */
        jnz         .Lrow

.Ldone:
        popq        %r14
        popq        %r13
        popq        %r12
        popq        %rbx
        ret

        .size   trmm, .-trmm
        .section .note.GNU-stack,"",@progbits
