/*
 * gemm -- C = alpha * A * B + beta * C
 *
 * void gemm(long ni, long nj, long nk,
 *           double alpha, double beta,
 *           double *C, const double *A, const double *B);
 *
 * Row-major storage:
 *   A : ni x nk,  A[i][k] = A[i*nk + k],  stride nk*8 bytes
 *   B : nk x nj,  B[k][j] = B[k*nj + j],  stride nj*8 bytes
 *   C : ni x nj,  C[i][j] = C[i*nj + j],  stride nj*8 bytes
 *
 * Algorithm: for each row i and each block of up to 4 columns of C
 *      sum = 0
 *      for k = 0 .. nk-1:  sum += A[i][k] * B[k][j..j+3]
 *      C[i][j..j+3] = alpha * sum + beta * C[i][j..j+3]
 * which gives exactly the same floating point operation order as a naive
 * reference implementation (products accumulated in k order, then one
 * alpha multiply, one beta multiply and one add).
 *
 * Tail columns (1..3 of them) are handled with VMASKMOVPD, using one
 * sign-bit mask per lane (0x8000... = enabled).  All memory ops are the
 * unaligned forms, so no alignment of the arrays is assumed.
 */

        .text
        .p2align 4
        .globl  gemm
        .type   gemm, @function
gemm:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* Arguments (System V AMD64):
         *   rdi = ni, rsi = nj, rdx = nk,
         *   xmm0 = alpha, xmm1 = beta,
         *   rcx = C, r8 = A, r9 = B
         */
        movq    %rsi, %r12
        shlq    $3, %r12                /* r12 = S_B = S_C = nj*8      */
        movq    %rdx, %r13
        shlq    $3, %r13                /* r13 = S_A = nk*8            */
        movq    %rdx, %r14              /* r14 = nk (k loop count)     */
        movq    %rdi, %rbx              /* rbx = rows remaining (ni)   */
        movq    %rcx, %rdi              /* rdi = C row pointer         */

        leaq    mask_table(%rip), %r15
        vbroadcastsd %xmm0, %ymm2       /* ymm2 = alpha in all lanes   */
        vbroadcastsd %xmm1, %ymm3       /* ymm3 = beta  in all lanes   */

        .p2align 4
row_loop:
        xorl    %r11d, %r11d            /* j_off = 0                   */

        .p2align 4
col_loop:
        /* e = min(4, (S_C - j_off)/8) : number of live columns in block */
        movq    %r12, %r10
        subq    %r11, %r10              /* remaining bytes in the row  */
        shrq    $3, %r10                /* remaining columns           */
        cmpq    $4, %r10
        jbe     .Lblock_ready
        movl    $4, %r10
.Lblock_ready:
        movq    %r10, %rdx
        shlq    $3, %rdx                /* step = 8*e bytes            */
        decq    %r10                    /* mask entry index = e-1      */
        shlq    $5, %r10                /* byte offset = (e-1)*32      */
        vmovapd (%r15,%r10), %ymm7      /* ymm7 = block mask           */

        leaq    (%rdi,%r11), %rcx       /* rcx = &C[i][j]              */
        leaq    (%r9,%r11), %rsi        /* rsi = &B[0][j]              */
        addq    %rdx, %r11              /* j_off += step (advance now) */

        /* sum = 0 ; a_ptr = &A[i][0] ; b_ptr = &B[0][j] ; k = nk */
        vxorpd  %ymm4, %ymm4, %ymm4
        movq    %r14, %rdx
        movq    %r8, %rax

        .p2align 4
k_loop:
        vbroadcastsd (%rax), %ymm5      /* ymm5 = A[i][k] in all lanes */
        vmaskmovpd (%rsi), %ymm7, %ymm6 /* B[k][j..j+3]  (masked)      */
        vmulpd  %ymm5, %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        addq    $8, %rax                /* next element of the A row   */
        addq    %r12, %rsi              /* next row of B               */
        decq    %rdx
        jnz     k_loop

        /* C[i][j..j+3] = alpha * sum + beta * C[i][j..j+3] */
        vmaskmovpd (%rcx), %ymm7, %ymm6 /* C block (masked)            */
        vmulpd  %ymm3, %ymm6, %ymm6     /* beta * C                    */
        vmulpd  %ymm2, %ymm4, %ymm4     /* alpha * sum                 */
        vaddpd  %ymm6, %ymm4, %ymm4
        vmaskmovpd %ymm4, %ymm7, (%rcx)

        cmpq    %r12, %r11              /* j_off < S_C ?               */
        jb      col_loop

        addq    %r12, %rdi              /* next row of C               */
        addq    %r13, %r8               /* next row of A               */
        decq    %rbx
        jnz     row_loop

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   gemm, .-gemm


        .section .rodata
        .align  32
        /* mask table: entry e-1 enables lanes 0..e-1 (sign bit = 1) */
mask_table:
        .quad   0x8000000000000000, 0, 0, 0                  /* 1 lane */
        .quad   0x8000000000000000, 0x8000000000000000, 0, 0  /* 2 lanes */
        .quad   0x8000000000000000, 0x8000000000000000
        .quad   0x8000000000000000, 0                          /* 3 lanes */
        .quad   0x8000000000000000, 0x8000000000000000
        .quad   0x8000000000000000, 0x8000000000000000         /* 4 lanes */

        .section .note.GNU-stack,"",@progbits
