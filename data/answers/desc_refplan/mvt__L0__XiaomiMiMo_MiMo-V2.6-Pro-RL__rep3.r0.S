/* mvt(n, x1, x2, y_1, y_2, A)
 *
 *   for (i = 0; i < n; i++)
 *       for (j = 0; j < n; j++)
 *           x1[i] += A[i*n + j] * y_1[j];
 *   for (i = 0; i < n; i++)
 *       for (j = 0; j < n; j++)
 *           x2[i] += A[j*n + i] * y_2[j];
 *
 * (A is row-major, so the second loop is x2[j] += A[i*n + j] * y_2[i]
 *  which is done together with the first one while scanning row i.)
 *
 * System V AMD64:  rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 */

        .text
        .globl  mvt
        .type   mvt, @function

mvt:
        movq    %rdi, %rax
        andq    $-4, %rax                 /* rax = n & ~3 : end of the vector part */
        xorl    %r10d, %r10d              /* r10 = i = 0 */

.Lrow:
        cmpq    %rdi, %r10
        jge     .Ldone

        /* --- start row i --------------------------------------------------- */
        vxorpd  %ymm2, %ymm2, %ymm2               /* 4-lane dot product accumulator */
        vbroadcastsd (%r8,%r10,8), %ymm3          /* ymm3 = y_2[i] in every lane    */
        xorl    %r11d, %r11d                      /* r11 = j = 0 */

.Lvec:
        cmpq    %rax, %r11
        jge     .Lreduce

        vmovupd (%r9,%r11,8),  %ymm0              /* A[i][j .. j+3]  */
        vmovupd (%rcx,%r11,8), %ymm1              /* y_1[j .. j+3]   */
        vmulpd  %ymm1, %ymm0, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2               /* dot product lanes */

        vmulpd  %ymm3, %ymm0, %ymm5               /* A[i][j..j+3] * y_2[i] */
        vaddpd  (%rdx,%r11,8), %ymm5, %ymm5
        vmovupd %ymm5, (%rdx,%r11,8)              /* x2[j .. j+3] += ...   */

        addq    $4, %r11
        jmp     .Lvec

.Lreduce:
        /* horizontal sum of the four lanes into xmm2[0] */
        vextractf128 $1, %ymm2, %xmm4             /* xmm4 = [lane2, lane3]   */
        vaddpd  %xmm4, %xmm2, %xmm2               /* xmm2 = [l0+l2, l1+l3]   */
        vpermilpd $1, %xmm2, %xmm5                /* xmm5 = [l1+l3, l0+l2]   */
        vaddsd  %xmm5, %xmm2, %xmm2               /* xmm2[0] = total         */

.Lscalar:
        cmpq    %rdi, %r11
        jge     .Laccumulate

        vmovsd  (%r9,%r11,8),  %xmm0              /* A[i][j] */
        vmovsd  (%rcx,%r11,8), %xmm1              /* y_1[j]  */
        vmulsd  %xmm1, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2               /* sum += A[i][j]*y_1[j] */

        vmulsd  %xmm3, %xmm0, %xmm4               /* xmm3[0] = y_2[i]      */
        vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%r11,8)              /* x2[j] += A[i][j]*y_2[i] */

        incq    %r11
        jmp     .Lscalar

.Laccumulate:
        vaddsd  (%rsi,%r10,8), %xmm2, %xmm2       /* x1[i] += sum */
        vmovsd  %xmm2, (%rsi,%r10,8)

        incq    %r10
        leaq    (%r9,%rdi,8), %r9                 /* next row: A += 8*n */
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret

        .size   mvt, .-mvt
        .section .note.GNU-stack,"",@progbits
