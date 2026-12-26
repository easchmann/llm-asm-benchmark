/* void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 * C (n x n, row-major) lower triangle (j <= i) := alpha * A * A^T + beta * C
 * A is n x m, row-major. Entries above the diagonal are not touched.
 *
 * SysV args: rdi=n, rsi=m, xmm0=alpha, xmm1=beta, rdx=C, rcx=A
 * Uses SSE2 only (no AVX-512). Makes no calls. Unaligned loads (movupd).
 */

        .text
        .globl  syrk
        .type   syrk, @function

syrk:
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Ldone                  /* n <= 0: nothing to do */

        mov     %rdi, %r12              /* r12 = n                    */
        mov     %rsi, %r13              /* r13 = m                    */
        mov     %rdx, %r14              /* r14 = pointer to C row i   */
        mov     %rcx, %r15              /* r15 = pointer to A row i   */

        mov     %r13, %r8
        shl     $3, %r8                 /* r8 = A row stride (m*8)    */
        mov     %r12, %r9
        shl     $3, %r9                 /* r9 = C row stride (n*8)    */

        xor     %r10, %r10              /* r10 = i                    */

.Lrow:
        cmp     %r12, %r10              /* i < n ?                    */
        jge     .Ldone

        xor     %r11, %r11              /* r11 = j = 0                */
        mov     %rcx, %rax              /* rax = pointer to A row j   */

.Lcol:
        cmp     %r10, %r11              /* j <= i ?                   */
        jg      .Lnext_row

        /* dot = sum_k A[i][k] * A[j][k] */
        mov     %r15, %rsi              /* p = A row i               */
        mov     %rax, %rdi              /* q = A row j               */
        mov     %r13, %rdx              /* remaining = m             */
        xorpd   %xmm2, %xmm2
        xorpd   %xmm3, %xmm3

        cmp     $4, %rdx
        jb      .Ltail2
.Lloop4:
        movupd  (%rsi), %xmm4
        movupd  (%rdi), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm2
        movupd  16(%rsi), %xmm6
        movupd  16(%rdi), %xmm7
        mulpd   %xmm7, %xmm6
        addpd   %xmm6, %xmm3
        add     $32, %rsi
        add     $32, %rdi
        sub     $4, %rdx
        cmp     $4, %rdx
        jae     .Lloop4

.Ltail2:
        cmp     $2, %rdx
        jb      .Ltail1
        movupd  (%rsi), %xmm4
        movupd  (%rdi), %xmm5
        mulpd   %xmm5, %xmm4
        addpd   %xmm4, %xmm2
        add     $16, %rsi
        add     $16, %rdi
        sub     $2, %rdx

.Ltail1:
        test    %rdx, %rdx
        jz      .Lreduce
        movsd   (%rsi), %xmm4
        mulsd   (%rdi), %xmm4
        addsd   %xmm4, %xmm2

.Lreduce:
        addpd   %xmm3, %xmm2            /* combine the two accumulators */
        movapd  %xmm2, %xmm3
        unpckhpd %xmm3, %xmm3           /* xmm3.lo = high lane        */
        addsd   %xmm3, %xmm2            /* xmm2.lo = dot              */

        /* C[i][j] = beta * C[i][j] + alpha * dot */
        mulsd   %xmm0, %xmm2
        movsd   (%r14, %r11, 8), %xmm4
        mulsd   %xmm1, %xmm4
        addsd   %xmm2, %xmm4
        movsd   %xmm4, (%r14, %r11, 8)

        inc     %r11
        add     %r8, %rax               /* next A row j               */
        jmp     .Lcol

.Lnext_row:
        inc     %r10
        add     %r8, %r15               /* next A row i               */
        add     %r9, %r14               /* next C row i               */
        jmp     .Lrow

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
