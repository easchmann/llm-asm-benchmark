/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * A is n x m row-major.  Computes:
 *     s[j] = 0.0                              j = 0 .. m-1
 *     for i = 0 .. n-1:
 *         q[i] = sum_j A[i*m+j] * p[j]
 *         s[j] += r[i] * A[i*m+j]             j = 0 .. m-1
 *
 * System V AMD64: m->rdi, n->rsi, A->rdx, s->rcx, q->r8, p->r9, r->8(%rsp)
 * Inner loop is vectorized with 4-wide AVX double operations (no AVX-512).
 */
        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        /* 7th argument (r) sits at 8(%rsp) at function entry */
        movq    8(%rsp), %rax
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rax,  %r15             /* r15 -> current r[i]                */
        movq    %rdx,  %rbx             /* rbx -> current row of A            */
        movq    %rcx,  %r12             /* r12 -> s (base)                    */
        movq    %r8,   %r13             /* r13 -> q (current element)         */
        movq    %r9,   %r14             /* r14 -> p (base)                    */
        movq    %rdi,  %r8
        shlq    $3,    %r8              /* r8 = m*8 (A row stride in bytes)   */

        /* ---------------- s[0 .. m-1] = 0.0 ---------------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = 0.0                         */
        movq    %r12, %rax              /* rax = &s[0]                        */
        movq    %rdi, %rcx
        andq    $-4,  %rcx
        je      .Lzs_tail
.Lzs_vec:
        vmovupd %ymm0, (%rax)
        addq    $32,  %rax
        subq    $4,   %rcx
        jne     .Lzs_vec
.Lzs_tail:
        movq    %rdi, %rcx
        andq    $3,   %rcx
        je      .Lzs_done
.Lzs_loop:
        vmovsd  %xmm0, (%rax)
        addq    $8,   %rax
        decq    %rcx
        jne     .Lzs_loop
.Lzs_done:

        /* ---------------- for i = 0 .. n-1 ---------------- */
        .p2align 4
.Louter:
        vbroadcastsd (%r15), %ymm2      /* ymm2 = r[i] (all lanes)            */
        vxorpd  %ymm3, %ymm3, %ymm3     /* ymm3 = q[i] 4-lane accumulator     */
        vpxor   %xmm6, %xmm6, %xmm6     /* xmm6 = q[i] scalar tail accum.     */

        movq    %rbx, %rax              /* rax -> &A[i*m + j]                 */
        movq    %r12, %r9               /* r9  -> &s[j]                       */
        movq    %r14, %r10              /* r10 -> &p[j]                       */
        movq    %rdi, %rcx
        andq    $-4,  %rcx
        je      .Ltail

        .p2align 4
.Lvloop:
        vmovupd (%rax), %ymm0           /* ymm0 = A[i*m+j .. j+3]             */
        vmovupd (%r9),  %ymm1           /* ymm1 = s[j .. j+3]                 */
        vmulpd  %ymm2,  %ymm0, %ymm4    /* ymm4 = r[i] * A                    */
        vaddpd  %ymm4,  %ymm1, %ymm1    /* ymm1 = s + r[i]*A                  */
        vmovupd %ymm1,  (%r9)           /* s[j .. j+3] updated                */
        vmovupd (%r10), %ymm5           /* ymm5 = p[j .. j+3]                 */
        vmulpd  %ymm0,  %ymm5, %ymm5    /* ymm5 = A * p                       */
        vaddpd  %ymm5,  %ymm3, %ymm3    /* acc += A*p                         */
        addq    $32,  %rax
        addq    $32,  %r9
        addq    $32,  %r10
        subq    $4,   %rcx
        jne     .Lvloop

.Ltail:
        movq    %rdi, %rcx
        andq    $3,   %rcx
        je      .Lrowend
.Ltloop:
        vmovsd  (%rax), %xmm0           /* xmm0 = A[i*m+j]                    */
        vmovsd  (%r9),  %xmm1           /* xmm1 = s[j]                        */
        vmulsd  %xmm2,  %xmm0, %xmm4    /* xmm4 = r[i] * A                    */
        vaddsd  %xmm4,  %xmm1, %xmm1
        vmovsd  %xmm1,  (%r9)           /* s[j] updated                       */
        vmovsd  (%r10), %xmm5           /* xmm5 = p[j]                        */
        vmulsd  %xmm5,  %xmm0, %xmm5    /* xmm5 = A * p                       */
        vaddsd  %xmm5,  %xmm6, %xmm6    /* tail acc += A*p                    */
        addq    $8,   %rax
        addq    $8,   %r9
        addq    $8,   %r10
        decq    %rcx
        jne     .Ltloop

.Lrowend:
        vextractf128 $1, %ymm3, %xmm0   /* xmm0 = {L2, L3}                    */
        vaddpd  %xmm0,  %xmm3, %xmm3    /* xmm3 = {L0+L2, L1+L3}              */
        vaddsd  %xmm6,  %xmm3, %xmm3    /* fold in the tail partial sum       */
        vunpckhpd %xmm3, %xmm3, %xmm4   /* xmm4 = {L1+L3, L1+L3}              */
        vaddsd  %xmm4,  %xmm3, %xmm3    /* total sum                          */
        vmovsd  %xmm3,  (%r13)          /* q[i] = sum_j A[i*m+j]*p[j]         */

        addq    $8,   %r13              /* next q element                     */
        addq    $8,   %r15              /* next r element                     */
        addq    %r8,  %rbx              /* next row of A                      */
        decq    %rsi
        jne     .Louter

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
