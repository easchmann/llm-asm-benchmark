/* mvt: x1 += A * y_1 ; x2 += A^T * y_2
 *
 * System V args: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
 * A is row-major n x n, element (i,j) at A[i*n + j].
 * Only caller-saved registers are used; no stack frame, no calls.
 */

        .text
        .globl  mvt
        .type   mvt, @function
        .p2align 4
mvt:
        movq    %rdi, %rax              /* rax = n                */
        andq    $-4, %rax               /* rax = n & -4 (k*4)     */
        xorl    %r10d, %r10d            /* i = 0                  */

.Lrow:
        xorl    %r11d, %r11d            /* j = 0                  */
        vxorpd  %ymm2, %ymm2, %ymm2     /* dot product accumulator*/
        vbroadcastsd (%r8,%r10,8), %ymm3 /* y_2[i] in all lanes;
                                            xmm3.lane0 = y_2[i]   */

        .p2align 4
.Lvec:
        cmpq    %rax, %r11
        jae     .Lreduce
        vmovupd (%r9,%r11,8), %ymm0     /* A[i][j..j+3]           */
        vmovupd (%rcx,%r11,8), %ymm1    /* y_1[j..j+3]            */
        vmulpd  %ymm1, %ymm0, %ymm4
        vaddpd  %ymm4, %ymm2, %ymm2     /* dot += A row * y_1     */
        vmulpd  %ymm3, %ymm0, %ymm5     /* A row * y_2[i]         */
        vaddpd  (%rdx,%r11,8), %ymm5, %ymm5
        vmovupd %ymm5, (%rdx,%r11,8)    /* x2[j..j+3] += ...      */
        addq    $4, %r11
        jmp     .Lvec

.Lreduce:
        /* horizontal reduction of ymm2 into xmm2[0] */
        vextractf128 $1, %ymm2, %xmm1
        vaddpd  %xmm1, %xmm2, %xmm2     /* [lo0+hi0, lo1+hi1]     */
        vhaddpd %xmm2, %xmm2, %xmm2     /* lane0 = total sum      */

        .p2align 4
.Lscalar:
        cmpq    %rdi, %r11
        jae     .Lstore
        vmovsd  (%r9,%r11,8), %xmm0     /* A[i][j]                */
        vmovsd  (%rcx,%r11,8), %xmm4    /* y_1[j]                 */
        vmulsd  %xmm4, %xmm0, %xmm4
        vaddsd  %xmm4, %xmm2, %xmm2     /* dot += A[i][j]*y_1[j]  */
        vmulsd  %xmm3, %xmm0, %xmm4     /* A[i][j] * y_2[i]       */
        vaddsd  (%rdx,%r11,8), %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx,%r11,8)    /* x2[j] += ...           */
        incq    %r11
        jmp     .Lscalar

.Lstore:
        vmovsd  (%rsi,%r10,8), %xmm4
        vaddsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi,%r10,8)    /* x1[i] += dot           */

        incq    %r10
        cmpq    %rdi, %r10
        jae     .Ldone
        leaq    (%r9,%rdi,8), %r9       /* r9 += 8*n : next row   */
        jmp     .Lrow

.Ldone:
        vzeroupper
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
