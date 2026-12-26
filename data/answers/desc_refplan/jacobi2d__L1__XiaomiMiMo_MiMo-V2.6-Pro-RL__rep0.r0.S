/* jacobi2d(long tsteps, long n, double *A, double *B)
 *
 * A and B are n x n matrices stored row-major (element (i,j) at i*n + j).
 * Both carry input and output.  For every interior point 1 <= i,j <= n-2
 * the following is repeated tsteps times:
 *
 *     B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
 *     A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
 *
 * Border rows and columns of both arrays are never written.
 *
 * GNU as, AT&T syntax, x86-64 System V ABI, AVX (256-bit), no AVX-512.
 *
 * Register usage:
 *   rdi   remaining half-steps (2 * tsteps); source/destination roles alternate
 *   rsi   n
 *   rdx   base of the current source matrix
 *   rcx   base of the current destination matrix
 *   rbx   source row i-1          (callee saved, pushed/popped)
 *   r10   source row i
 *   r12   source row i+1          (callee saved, pushed/popped)
 *   r11   destination row i
 *   r8    rows still to process (n-2), counted down
 *   r9    column j
 *   rax   end of the vector part of the row, later the scalar limit n-1
 *   ymm15 0.2 broadcast to four lanes
 */

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        pushq   %rbx
        pushq   %r12

        testq   %rdi, %rdi
        jle     .Lret                       /* tsteps <= 0: nothing to do */

        addq    %rdi, %rdi                  /* half-steps = 2 * tsteps */
        vbroadcastsd .LC0(%rip), %ymm15     /* 0.2 in four lanes */

.Lhalf:
        /* row pointers: i starts at 1 */
        movq    %rdx, %rbx                  /* source row i-1 */
        leaq    (%rdx,%rsi,8), %r10         /* source row i   */
        leaq    (%r10,%rsi,8), %r12         /* source row i+1 */
        leaq    (%rcx,%rsi,8), %r11         /* destination row i */

        movq    %rsi, %r8
        subq    $2, %r8                     /* n-2 interior rows */

.Lrow:
        /* end of the vector part: 1 + ((n-2) & -4), end exclusive */
        movq    %rsi, %rax
        subq    $2, %rax
        andq    $-4, %rax
        incq    %rax

        movl    $1, %r9d                    /* j = 1 */
        jmp     .Lvec_test
.Lvec:
        vmovupd (%r10,%r9,8), %ymm0         /* centre   row i,     j .. j+3   */
        vmovupd -8(%r10,%r9,8), %ymm1       /* left     row i,     j-1 .. j+2 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r10,%r9,8), %ymm1        /* right    row i,     j+1 .. j+4 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r12,%r9,8), %ymm1         /* row i+1  same columns j .. j+3 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%rbx,%r9,8), %ymm1         /* row i-1  same columns j .. j+3 */
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0        /* * 0.2, left to right sum above */
        vmovupd %ymm0, (%r11,%r9,8)         /* destination row i, j .. j+3    */
        addq    $4, %r9
.Lvec_test:
        cmpq    %rax, %r9
        jl      .Lvec

        /* scalar leftovers: j .. n-2 */
        movq    %rax, %r9                   /* continue where the vector stopped */
        leaq    -1(%rsi), %rax              /* exclusive limit n-1 */
        jmp     .Lsca_test
.Lsca:
        vmovsd  (%r10,%r9,8), %xmm0         /* centre */
        vmovsd  -8(%r10,%r9,8), %xmm1       /* left   */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%r10,%r9,8), %xmm1        /* right  */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r12,%r9,8), %xmm1         /* row i+1 */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%rbx,%r9,8), %xmm1         /* row i-1 */
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0        /* * 0.2, same sum order as the vector part */
        vmovsd  %xmm0, (%r11,%r9,8)
        incq    %r9
.Lsca_test:
        cmpq    %rax, %r9
        jl      .Lsca

        /* next row: all four row pointers advance by one row (8*n bytes) */
        leaq    (%rbx,%rsi,8), %rbx
        leaq    (%r10,%rsi,8), %r10
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r11,%rsi,8), %r11
        decq    %r8
        jnz     .Lrow

        /* source and destination swap roles for the next half-step */
        xchgq   %rdx, %rcx
        decq    %rdi
        jnz     .Lhalf

.Lret:
        vzeroupper
        popq    %r12
        popq    %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.LC0:
        .quad   0x3fc999999999999a          /* double 0.2 */

        .section .note.GNU-stack,"",@progbits
