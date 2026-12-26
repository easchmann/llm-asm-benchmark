/* mvt: x1 += A * y_1 ; x2 += A^T * y_2
 *
 *   void mvt(long n, double *x1, double *x2,
 *            const double *y_1, const double *y_2, const double *A);
 *
 * A is n x n, row-major.  System V AMD64, GNU as, AT&T syntax.
 * Uses only SSE2 / AVX / AVX2 (no FMA, no AVX-512), calls nothing.
 */

        .text
        .globl  mvt
        .type   mvt, @function
mvt:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ------- persistent register setup --------------------------- */
        movq    %rdi, %rbx              /* rbx = n                      */
        movq    %rsi, %r12              /* r12 = x1                     */
        movq    %rdx, %r13              /* r13 = x2                     */
        movq    %r9,  %r14              /* r14 = A                      */
        leaq    (,%rbx,8), %r11         /* r11 = row stride = 8*n bytes */

        /* =================================================================
         * PASS 1 :  x1 += A * y_1        (outer i, inner j = dot product)
         * ================================================================= */
        movq    %rcx, %r15              /* r15 = y_1                    */
        movq    %r14, %rax              /* rax = pointer to row i of A  */
        movq    %r12, %rsi              /* rsi = &x1[i]                 */
        movq    %rbx, %r10              /* r10 = row counter            */

.Lrow1:
        movq    %rax, %rcx              /* running pointer in A row     */
        movq    %r15, %rdx              /* running pointer in y_1       */
        vxorpd  %ymm0, %ymm0, %ymm0     /* accumulator 0                */
        vxorpd  %ymm1, %ymm1, %ymm1     /* accumulator 1                */
        vxorpd  %ymm5, %ymm5, %ymm5     /* scalar-tail accumulator      */

        /* (a) blocks of 8 doubles = 64 bytes, count = n >> 3 */
        movq    %rbx, %r9
        shrq    $3, %r9
        jz      .Lblk1_done
.Lblk1:
        vmovupd (%rcx), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

        vmovupd 32(%rcx), %ymm2
        vmovupd 32(%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm1, %ymm1

        addq    $64, %rcx
        addq    $64, %rdx
        decq    %r9
        jnz     .Lblk1
.Lblk1_done:

        /* (b) one optional extra group of 4 doubles = 32 bytes */
        movq    %rbx, %rdi
        shrq    $2, %rdi
        andl    $1, %edi                /* ((n >> 2) & 1) */
        jz      .Lodd1_done
        vmovupd (%rcx), %ymm2
        vmovupd (%rdx), %ymm3
        vmulpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rcx
        addq    $32, %rdx
.Lodd1_done:

        /* (c) scalar tail: n & 3 elements */
        movq    %rbx, %rdi
        andl    $3, %edi
        jz      .Ltail1_done
.Ltail1:
        vmovsd  (%rcx), %xmm2
        vmulsd  (%rdx), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5
        addq    $8, %rcx
        addq    $8, %rdx
        decq    %rdi
        jnz     .Ltail1
.Ltail1_done:

        /* (d) horizontal reduction + x1[i] += sum */
        vaddpd  %ymm1, %ymm0, %ymm0
        vextractf128 $1, %ymm0, %xmm2
        vaddpd  %xmm2, %xmm0, %xmm0
        vhaddpd %xmm0, %xmm0, %xmm0
        vaddsd  %xmm5, %xmm0, %xmm0
        vaddsd  (%rsi), %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)

        addq    %r11, %rax              /* next row of A                */
        addq    $8, %rsi                /* next element of x1           */
        decq    %r10
        jnz     .Lrow1

        /* =================================================================
         * PASS 2 :  x2 += A^T * y_2      (outer j, inner k = saxpy on x2)
         * ================================================================= */
        movq    %r8, %r15              /* r15 = y_2                     */
        movq    %r15, %rax             /* rax = running ptr in y_2      */
        movq    %r14, %r8              /* r8  = running ptr to rows of A*/
        movq    %rbx, %r10             /* r10 = row counter             */

.Lrow2:
        vbroadcastsd (%rax), %ymm3      /* all 4 lanes = y_2[j]         */
        movq    %r8, %rcx              /* running pointer in A row      */
        movq    %r13, %rsi             /* x2 restarts at [0] each row   */

        /* (a) vector groups of 4 doubles = 32 bytes, count = n >> 2 */
        movq    %rbx, %rdx
        shrq    $2, %rdx
        jz      .Lvec2_done
.Lvec2:
        vmovupd (%rcx), %ymm4
        vmulpd  %ymm3, %ymm4, %ymm4
        vaddpd  (%rsi), %ymm4, %ymm4
        vmovupd %ymm4, (%rsi)
        addq    $32, %rcx
        addq    $32, %rsi
        decq    %rdx
        jnz     .Lvec2
.Lvec2_done:

        /* (b) scalar tail: n & 3 elements */
        movq    %rbx, %rdi
        andl    $3, %edi
        jz      .Ltail2_done
.Ltail2:
        vmovsd  (%rcx), %xmm6
        vmulsd  %xmm3, %xmm6, %xmm6     /* low lane of ymm3 = y_2[j]    */
        vmovsd  (%rsi), %xmm7
        vaddsd  %xmm6, %xmm7, %xmm7
        vmovsd  %xmm7, (%rsi)
        addq    $8, %rcx
        addq    $8, %rsi
        decq    %rdi
        jnz     .Ltail2
.Ltail2_done:

        addq    $8, %rax                /* next y_2[j]                  */
        addq    %r11, %r8               /* next row of A                */
        decq    %r10
        jnz     .Lrow2

        /* ------- epilogue -------------------------------------------- */
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
