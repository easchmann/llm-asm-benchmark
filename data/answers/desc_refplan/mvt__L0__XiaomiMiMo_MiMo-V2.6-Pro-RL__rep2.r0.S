/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * x1[i] += sum_j A[i*n + j] * y_1[j]
 * x2[i] += sum_j A[j*n + i] * y_2[j]
 *
 * Both products are produced in a single pass over the rows of A:
 *   while scanning row i we accumulate row i . y_1  (for x1[i])
 *   and add A[i][j]*y_2[i] to x2[j] for each j  (for the x2 product).
 *
 * GNU assembler, AT&T syntax, x86-64 System V ABI, AVX (no AVX-512).
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        /* rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A      */
        /* Only caller-saved registers are used: nothing is put on the stack. */

        movq    %rdi, %rax
        andq    $-4, %rax               /* rax = n & ~3 : vector body length */
        xorl    %r10d, %r10d            /* r10 = i (row index)               */

.Lrow:
        cmpq    %rdi, %r10
        jge     .Ldone

        vxorpd  %ymm2, %ymm2, %ymm2     /* ymm2 = 4-lane dot accumulator     */
        vbroadcastsd (%r8,%r10,8), %ymm3  /* ymm3 = y_2[i] in every lane     */

        xorl    %r11d, %r11d            /* r11 = j (column index)            */
        cmpq    %rax, %r11
        jge     .Lscalar

/* ---- vector tail of the row: columns j .. j+3 (4 at a time) ----------- */
.Lvec:
        vmovupd (%r9,%r11,8), %ymm4     /* ymm4 = A[i][j..j+3]               */
        vmovupd (%rcx,%r11,8), %ymm5    /* ymm5 = y_1[j..j+3]                */
        vmulpd  %ymm5, %ymm4, %ymm6     /* A * y_1                           */
        vaddpd  %ymm6, %ymm2, %ymm2     /* accumulate the dot product        */
        vmulpd  %ymm3, %ymm4, %ymm6     /* A * y_2[i]                        */
        vmovupd (%rdx,%r11,8), %ymm5    /* x2[j..j+3] (exits unchanged)      */
        vaddpd  %ymm6, %ymm5, %ymm5     /* ... + A * y_2[i]                  */
        vmovupd %ymm5, (%rdx,%r11,8)
        addq    $4, %r11
        cmpq    %rax, %r11
        jl      .Lvec

/* ---- horizontal reduction of the 4-lane dot product ------------------ */
.Lscalar:
        vextractf128 $1, %ymm2, %xmm4
        vaddpd  %xmm4, %xmm2, %xmm5     /* xmm5[0] = 0+1, xmm5[1] = 2+3      */
        vpermilpd $1, %xmm5, %xmm4      /* swap the two doubles              */
        vaddsd  %xmm4, %xmm5, %xmm6     /* xmm6 = full sum                   */

        cmpq    %rdi, %r11
        jge     .Lupd

/* ---- scalar tail of the row: columns r11 .. n-1 ---------------------- */
.Lsc:
        vmovsd  (%r9,%r11,8), %xmm4     /* A[i][j]                           */
        vmulsd  (%rcx,%r11,8), %xmm4, %xmm5   /* A[i][j] * y_1[j]            */
        vaddsd  %xmm5, %xmm6, %xmm6     /* sum += ...                        */
        vmulsd  %xmm3, %xmm4, %xmm5     /* A[i][j] * y_2[i]                  */
        vmovsd  (%rdx,%r11,8), %xmm7
        vaddsd  %xmm5, %xmm7, %xmm7     /* x2[j] += A[i][j] * y_2[i]         */
        vmovsd  %xmm7, (%rdx,%r11,8)
        addq    $1, %r11
        cmpq    %rdi, %r11
        jl      .Lsc

/* ---- publish x1[i] and step to the next row of A --------------------- */
.Lupd:
        vaddsd  (%rsi,%r10,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%rsi,%r10,8)    /* x1[i] = x1[i] + sum(j)            */
        leaq    (%r9,%rdi,8), %r9       /* A row pointer += 8*n bytes        */
        addq    $1, %r10
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
