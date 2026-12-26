/*
 * void syrk(long n, long m, double alpha, double beta, double *C, const double *A);
 *
 * System V AMD64:  rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Only the lower triangle (j <= i) of C is updated.
 */

        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        pushq   %rbx
        vzeroupper

        movq    %rdx, %r9           /* r9  = current row of C  (C + 8*n*i)   */
        movq    %rcx, %r8           /* r8  = current row i of A (A + 8*m*i)  */
        movq    %rsi, %rbx
        andq    $-4, %rbx           /* rbx = m & -4  (vectorised part)       */
        xorl    %edx, %edx          /* i = 0, rdx = i counter                */

        /* registers held through the loops:
         *   rdi = n, rsi = m, rcx = A base, rbx = m & -4
         *   r8  = row i of A, r9 = row i of C
         *   r10 = row j of A, r11 = j
         *   rax = k (inside the dot product) / scratch
         *   xmm0 = alpha, xmm1 = beta ; ymm2 = dot accumulator
         */

        .p2align 4
.Lrow_loop:
        cmpq    %rdi, %rdx          /* while (i < n)                         */
        jge     .Ldone

        movq    %rcx, %r10          /* r10 = row j = 0 of A                  */
        xorl    %r11d, %r11d        /* j = 0                                 */

        .p2align 4
.Lcol_loop:
        cmpq    %rdx, %r11          /* while (j <= i)                        */
        jg      .Lcol_done

        /* ---- d = sum_k A[i][k] * A[j][k] ------------------------------ */
        vxorpd  %ymm2, %ymm2, %ymm2
        xorl    %eax, %eax          /* k = 0                                 */
        testq   %rbx, %rbx
        jz      .Ldot_reduce
        .p2align 4
.Lvec_loop:
        vmovupd (%r8,%rax,8), %ymm3
        vmulpd  (%r10,%rax,8), %ymm3, %ymm3
        vaddpd  %ymm3, %ymm2, %ymm2
        addq    $4, %rax
        cmpq    %rbx, %rax
        jl      .Lvec_loop

.Ldot_reduce:
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm2
        vhaddpd %xmm2, %xmm2, %xmm2 /* xmm2[0] = xmm2[1] = sum of 4 lanes    */

        cmpq    %rsi, %rax          /* scalar tail for the last m & 3 cols   */
        jge     .Ldot_done
        .p2align 4
.Lsca_loop:
        vmovsd  (%r8,%rax,8), %xmm3
        vmulsd  (%r10,%rax,8), %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        addq    $1, %rax
        cmpq    %rsi, %rax
        jl      .Lsca_loop
.Ldot_done:

        /* ---- C[i][j] = beta * C[i][j] + alpha * d ---------------------- */
        vmovsd  (%r9,%r11,8), %xmm4
        vmulsd  %xmm1, %xmm4, %xmm4     /* beta * C[i][j]                   */
        vmulsd  %xmm0, %xmm2, %xmm5     /* alpha * d                        */
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%r9,%r11,8)

        leaq    (%r10,%rsi,8), %r10     /* r10 += 8*m  (next row j of A)    */
        incq    %r11                    /* j++                              */
        jmp     .Lcol_loop

.Lcol_done:
        leaq    (%r9,%rdi,8), %r9       /* r9 += 8*n  (next row of C)       */
        leaq    (%r8,%rsi,8), %r8       /* r8 += 8*m  (next row i of A)     */
        incq    %rdx                    /* i++                              */
        jmp     .Lrow_loop

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   syrk, .-syrk
        .section .note.GNU-stack,"",@progbits
