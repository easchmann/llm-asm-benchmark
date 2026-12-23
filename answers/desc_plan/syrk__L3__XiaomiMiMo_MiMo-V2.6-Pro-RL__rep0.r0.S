/* ---------------------------------------------------------------------------
 *  syrk(long n, long m, double alpha, double beta, double *C, const double *A)
 *
 *  For every (i, j) with 0 <= j <= i < n:
 *      C[i][j] = alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k] + beta * C[i][j]
 *  Entries with j > i are never read and never written.
 *
 *  C is n x n, A is n x m, both row-major, 8 bytes per element.
 *  No calls, x86-64 System V, GNU assembler, AT&T syntax.  SSE2/AVX only.
 *
 *  Two corrections with respect to the written plan:
 *    - The dot-product accumulator is ymm6, *not* ymm0/ymm1: xmm0/xmm1 hold
 *      alpha and beta for the whole function and must not be clobbered.
 *    - On entry %rsp == 8 (mod 16); after the five pushes %rsp == 0 (mod 16),
 *      i.e. it is already 16-byte aligned, so the planned extra `sub $8,%rsp`
 *      would actually *misalign* it and is omitted.  (Nothing on the stack is
 *      used anyway.)
 * ---------------------------------------------------------------------------
 */

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 4
syrk:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15               /* rsp is now 16-byte aligned */

        movq    %rdi, %r12         /* r12 = n  (C row stride, scaled index) */
        movq    %rsi, %r13         /* r13 = m  (A row stride)               */
        movq    %rdx, %r14         /* r14 = C base                          */
        movq    %rcx, %r15         /* r15 = A base                          */
        /* %xmm0 = alpha, %xmm1 = beta : read-only for the whole function   */

        testq   %r12, %r12
        jle     .Ldone             /* n <= 0 : nothing to do (n >= 1 per spec) */

        movq    %r12, %rax         /* i countdown: n iterations             */
        movl    $1, %r10d          /* j iterations for row i = i+1          */
        movq    %r14, %rdi         /* rdi = &C[i][0]                        */
        movq    %r15, %rsi         /* rsi = &A[i][0]                        */

        .p2align 4
.Lrow:
        movq    %r15, %rbx         /* rbx = &A[j][0], starts at row 0       */
        movq    %rdi, %rcx         /* rcx = &C[i][j], starts at column 0    */
        movq    %r10, %r11         /* j countdown for this row              */

        .p2align 4
.Lcol:
        /* ---------------- dot product: sum_k A[i][k] * A[j][k] ----------- */
        movq    %rsi, %r8          /* walking pointer into row i of A       */
        movq    %rbx, %r9          /* walking pointer into row j of A       */
        vxorpd  %ymm6, %ymm6, %ymm6

        movq    %r13, %rdx
        shrq    $2, %rdx           /* nv = floor(m/4) full 256-bit chunks   */
        jz      .Lvec_done
        .p2align 4
.Lvec:
        vmovupd (%r8), %ymm2       /* A[i][k..k+3]                          */
        vmovupd (%r9), %ymm3       /* A[j][k..k+3]                          */
        vmulpd  %ymm3, %ymm2, %ymm4
        vaddpd  %ymm4, %ymm6, %ymm6
        addq    $32, %r8
        addq    $32, %r9
        decq    %rdx
        jnz     .Lvec
.Lvec_done:
        /* horizontal reduction of the 4 lanes of ymm6 -> scalar in xmm4    */
        vextractf128 $1, %ymm6, %xmm2      /* [a2, a3]                      */
        vaddpd  %xmm2, %xmm6, %xmm2        /* [a0+a2, a1+a3]                */
        vpermilpd $1, %xmm2, %xmm3         /* [a1+a3, a0+a2]                */
        vaddsd  %xmm3, %xmm2, %xmm4        /* xmm4 = a0+a1+a2+a3            */

        movq    %r13, %rdx
        andq    $3, %rdx           /* tail length = m & 3  (0,1,2,3)        */
        jz      .Lstore
        cmpq    $2, %rdx
        jl      .Ltail1            /* tail length == 1                      */
        /* tail length == 2 or 3: one 2-element chunk first                  */
        vmovupd (%r8), %xmm2       /* exactly the next two doubles          */
        vmovupd (%r9), %xmm3
        vmulpd  %xmm3, %xmm2, %xmm5        /* [p0, p1]                      */
        vpermilpd $1, %xmm5, %xmm3         /* [p1, p0]                      */
        vaddsd  %xmm5, %xmm4, %xmm4        /* + p0                          */
        vaddsd  %xmm3, %xmm4, %xmm4        /* + p1                          */
        addq    $16, %r8
        addq    $16, %r9
        cmpq    $2, %rdx
        je      .Lstore            /* tail length was 2                     */
        /* fall through: tail length was 3 -> one scalar element remains     */
.Ltail1:
        vmovsd  (%r8), %xmm2       /* exactly one double                    */
        vmovsd  (%r9), %xmm3
        vmulsd  %xmm3, %xmm2, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4

        /* ---------------- C[i][j] = alpha*dot + beta*C[i][j] ------------- */
.Lstore:
        vmulsd  %xmm4, %xmm0, %xmm2        /* alpha * dot                   */
        vmulsd  (%rcx), %xmm1, %xmm3       /* beta * C[i][j]                */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%rcx)              /* the only store for this element */

        addq    $8, %rcx                   /* next column of row i          */
        leaq    (%rbx,%r13,8), %rbx        /* next row of A (j+1)           */
        decq    %r11
        jnz     .Lcol

        incq    %r10                       /* next row: one more column     */
        leaq    (%rdi,%r12,8), %rdi        /* next C row: &C[i+1][0]        */
        leaq    (%rsi,%r13,8), %rsi        /* next A row: &A[i+1][0]        */
        decq    %rax
        jnz     .Lrow

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
