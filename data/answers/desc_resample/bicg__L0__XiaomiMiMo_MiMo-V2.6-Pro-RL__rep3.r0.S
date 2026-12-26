/*  void bicg(long m, long n, const double *A,
 *            double *s, double *q,
 *            const double *p, const double *r);
 *
 *  A is an n x m row-major matrix: element (i, j) = A[i*m + j].
 *
 *  Everything is computed with the very same roundings as the reference
 *  loops: every product is rounded once and then added once, and the
 *  q[i] accumulation keeps the strict j = 0 .. m-1 order.  The s update
 *  is vectorised over j (4 doubles per iteration), which is exact because
 *  each s[j] only sees one multiply/add per row.  No FMA is used.
 */

        .text
        .p2align 5
        .globl   bicg
        .type    bicg, @function
bicg:
        pushq    %rbx
        pushq    %rbp
        pushq    %r12
        pushq    %r13
        pushq    %r14
        pushq    %r15

        /* rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  r=8(%rsp) at entry */
        movq     %rdi, %r12          /* r12 = m              */
        movq     %rsi, %r13          /* r13 = n              */
        movq     %rdx, %r14          /* r14 = row pointer of A */
        movq     %rcx, %r15          /* r15 = s (base)       */
        movq     %r8,  %rbx          /* rbx = q write ptr    */
        movq     %r9,  %rbp          /* rbp = p (base)       */
        movq     56(%rsp), %rdx      /* rdx = r read ptr     */

        /* ---------------- s[i] = 0.0 , i = 0 .. m-1 ---------------- */
        vxorpd   %ymm0, %ymm0, %ymm0
        movq     %r15, %rdi
        movq     %r12, %rax
        shrq     $2, %rax            /* full 4-element blocks */
        testq    %rax, %rax
        je       .Lzero_tail
.Lzero_blk:
        vmovupd  %ymm0, (%rdi)
        addq     $32, %rdi
        decq     %rax
        jne      .Lzero_blk
.Lzero_tail:
        movq     %r12, %rax
        andq     $3, %rax            /* remaining elements   */
        je       .Ldone_first
.Lzero_lst:
        movq     $0, (%rdi)          /* 0.0                  */
        addq     $8, %rdi
        decq     %rax
        jne      .Lzero_lst
.Ldone_first:

        testq    %r13, %r13          /* n == 0 -> nothing more to do */
        je       .Lleave

        .p2align 4
.Lrow:                              /* for i = 0 .. n-1                */
        vbroadcastsd (%rdx), %ymm0  /* ymm0 = r[i]                     */
        addq     $8, %rdx
        vxorpd   %xmm6, %xmm6, %xmm6 /* q_acc = 0.0                    */

        movq     %r12, %rax
        shrq     $2, %rax            /* m/4 blocks                      */
        movq     %r14, %rdi          /* pointer into A row              */
        movq     %r15, %rcx          /* pointer into s                  */
        movq     %rbp, %rsi          /* pointer into p                  */
        testq    %rax, %rax
        je       .Ltail

        .p2align 4
.Lblk:
        vmovupd  (%rdi), %ymm1       /* a0..a3                          */
        vmovupd  (%rsi), %ymm2       /* p0..p3                          */
        vmovupd  (%rcx), %ymm4       /* s0..s3                          */

        vmulpd   %ymm0, %ymm1, %ymm3 /* r[i] * a                        */
        vaddpd   %ymm3, %ymm4, %ymm4 /* s + r[i]*a                      */
        vmovupd  %ymm4, (%rcx)       /* store s                         */

        vmulpd   %ymm2, %ymm1, %ymm5 /* t0..t3 = a*p                    */
        vextractf128 $1, %ymm5, %xmm7 /* [t2,t3]                       */
        vaddsd   %xmm5, %xmm6, %xmm6 /* acc += t0                       */
        vunpckhpd %xmm5, %xmm5, %xmm8 /* [t1,t1]                       */
        vaddsd   %xmm8, %xmm6, %xmm6 /* acc += t1                       */
        vaddsd   %xmm7, %xmm6, %xmm6 /* acc += t2                       */
        vunpckhpd %xmm7, %xmm7, %xmm8 /* [t3,t3]                       */
        vaddsd   %xmm8, %xmm6, %xmm6 /* acc += t3                       */

        addq     $32, %rdi
        addq     $32, %rsi
        addq     $32, %rcx
        decq     %rax
        jne      .Lblk

.Ltail:
        movq     %r12, %rax
        andq     $3, %rax            /* m & 3 leftover elements         */
        je       .Lrow_end
.Llst:
        vmovsd   (%rdi), %xmm1       /* a                               */
        vmovsd   (%rcx), %xmm4       /* s[j]                            */
        vmulsd   %xmm0, %xmm1, %xmm3 /* r[i] * a                        */
        vaddsd   %xmm3, %xmm4, %xmm4
        vmovsd   %xmm4, (%rcx)       /* s[j] = s[j] + r[i]*a            */
        vmulsd   (%rsi), %xmm1, %xmm5 /* a * p[j]                       */
        vaddsd   %xmm5, %xmm6, %xmm6 /* q_acc += a*p[j]                 */
        addq     $8, %rdi
        addq     $8, %rsi
        addq     $8, %rcx
        decq     %rax
        jne      .Llst

.Lrow_end:
        movq     %rdi, %r14          /* A row advanced by exactly 8*m   */
        vmovsd   %xmm6, (%rbx)       /* q[i] = q_acc                    */
        addq     $8, %rbx
        decq     %r13
        jne      .Lrow

.Lleave:
        vzeroupper
        popq     %r15
        popq     %r14
        popq     %r13
        popq     %r12
        popq     %rbp
        popq     %rbx
        ret

        .size    bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
