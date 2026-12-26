/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is stored row-major, n x m.  Column-vector s (m) and q (n) are outputs.
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 7th arg (r) at 8(%rsp)
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function

bicg:
        movq    8(%rsp), %r10           /* r10 = r (stack argument) */
        pushq   %rbx                    /* saved callee-saved reg   */

        /* ------------------------------------------------------- */
        /* s[j] = 0.0, j = 0 .. m-1                                */
        /* ------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0     /* zero vector             */
        movq    %rcx, %rbx              /* rbx = s                 */
        movq    %rdi, %r11              /* r11 = m                 */
        cmpq    $4, %r11
        jb      .Lz_tail
        movq    %r11, %rax
        shrq    $2, %rax                /* rax = m / 4             */
        .p2align 4
.Lz_vec:
        vmovupd %ymm0, (%rbx)           /* zero 4 doubles          */
        addq    $32, %rbx
        decq    %rax
        jnz     .Lz_vec
        andq    $3, %r11                /* r11 = m % 4             */
.Lz_tail:
        testq   %r11, %r11
        jz      .Lz_done
.Lz_tail_loop:
        vmovsd  %xmm0, (%rbx)           /* zero one double         */
        addq    $8, %rbx
        decq    %r11
        jnz     .Lz_tail_loop
.Lz_done:

        /* ------------------------------------------------------- */
        /* outer loop: i = 0 .. n-1                                */
        /* ------------------------------------------------------- */
        testq   %rsi, %rsi
        jle     .Lret

        .p2align 4
.Lrow:
        vbroadcastsd (%r10), %ymm15     /* ymm15 = r[i] (4 lanes)  */
        vmovsd  (%r10), %xmm14          /* xmm14 = r[i] (scalar)   */
        vxorpd  %ymm4, %ymm4, %ymm4     /* vector q accumulator    */
        vxorpd  %xmm12, %xmm12, %xmm12  /* scalar q accumulator    */
        movq    %rcx, %rbx              /* rbx = &s[0]             */
        movq    %r9, %rax               /* rax = &p[0]             */
        movq    %rdi, %r11              /* r11 = j counter         */
        cmpq    $4, %r11
        jb      .Lscalar_entry

        /* ---- main inner loop: 4 elements (j, j+1, j+2, j+3) ---- */
        .p2align 4
.Lvec:
        prefetcht0 512(%rdx)            /* A ahead                 */
        vmovupd (%rdx), %ymm0           /* A[i][j..j+3]            */
        vmovupd (%rbx), %ymm1           /* s[j..j+3]               */
        vmulpd  %ymm15, %ymm0, %ymm2    /* r[i] * A[i][j..j+3]     */
        vaddpd  %ymm2, %ymm1, %ymm1
        vmovupd %ymm1, (%rbx)           /* s[j..j+3] += r[i]*A     */
        vmovupd (%rax), %ymm3           /* p[j..j+3]               */
        vmulpd  %ymm3, %ymm0, %ymm3     /* A[i][j..j+3] * p[j..j+3]*/
        vaddpd  %ymm3, %ymm4, %ymm4     /* accumulate for q[i]     */
        addq    $32, %rdx
        addq    $32, %rbx
        addq    $32, %rax
        subq    $4, %r11
        cmpq    $4, %r11
        jae     .Lvec

        /* ---- remainder of the row: 0..3 elements, scalar ---- */
.Lscalar_entry:
        testq   %r11, %r11
        jz      .Lreduce
        .p2align 4
.Lscalar:
        vmovsd  (%rdx), %xmm0           /* A[i][j]                 */
        vmovsd  (%rbx), %xmm1           /* s[j]                    */
        vmulsd  %xmm14, %xmm0, %xmm2    /* r[i] * A[i][j]          */
        vaddsd  %xmm2, %xmm1, %xmm1
        vmovsd  %xmm1, (%rbx)           /* s[j] += r[i]*A[i][j]    */
        vmovsd  (%rax), %xmm3           /* p[j]                    */
        vmulsd  %xmm3, %xmm0, %xmm3     /* A[i][j] * p[j]          */
        vaddsd  %xmm3, %xmm12, %xmm12   /* q partial (scalar)      */
        addq    $8, %rdx
        addq    $8, %rbx
        addq    $8, %rax
        decq    %r11
        jnz     .Lscalar

        /* ---- horizontal reduction of the q accumulators ---- */
.Lreduce:
        vextractf128 $1, %ymm4, %xmm5   /* upper 2 lanes           */
        vaddpd  %xmm5, %xmm4, %xmm5     /* [a0+a2, a1+a3]          */
        vpermilpd $1, %xmm5, %xmm6      /* swap the two halves     */
        vaddsd  %xmm6, %xmm5, %xmm5     /* full vector sum         */
        vaddsd  %xmm12, %xmm5, %xmm5    /* plus scalar remainder   */
        vmovsd  %xmm5, (%r8)            /* q[i] = ...              */

        addq    $8, %r8                 /* next q element          */
        addq    $8, %r10                /* next r element          */
        decq    %rsi
        jnz     .Lrow

.Lret:
        vzeroupper
        popq    %rbx
        ret

        .size   bicg, .-bicg
        .section .note.GNU-stack, "", @progbits
