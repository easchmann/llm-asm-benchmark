/*
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r);
 *
 * A is an n x m matrix in row-major order: A[i*m + j] is element (i,j).
 * s, p : length m      q, r : length n
 *
 * Register / argument map (System V AMD64):
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r
 *
 * Inside the function:
 *   rbx = m
 *   r15 = pointer to the current row of A
 *   r12 = s (base)
 *   r13 = p (base)
 *   r14 = r (base)
 *   r8  = running pointer into q
 *   rdi = running row counter (n)
 *
 * Note: the definition of q[i] is a left-to-right accumulation
 * ("((a0*p0 + a1*p1) + a2*p2) + ..."), so the product/sum chain is kept in
 * strict j-order to be bit-for-bit identical to the reference C loop.
 * The update of s[j] is an elementwise independent operation, so it is
 * vectorised without changing any result bit.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* the 7th argument (r) is at [rsp+48] after the 5 pushes */
        movq    48(%rsp), %r14

        movq    %rdi, %rbx              /* rbx = m               */
        movq    %rsi, %rdi              /* rdi = row counter     */
        movq    %rdx, %r15              /* r15 = A (current row) */
        movq    %rcx, %r12              /* r12 = s               */
        movq    %r9,  %r13              /* r13 = p               */
        /* r8 still holds q */

        testq   %rbx, %rbx
        jz      .Ldone                  /* defensive: m == 0     */

        /* -----------------------------------------------------------
         * s[0 .. m-1] = 0
         * ----------------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r12, %rax              /* write pointer         */
        movq    %rbx, %rsi              /* remaining count       */
.Lzero_vec:
        cmpq    $4, %rsi
        jb      .Lzero_tail
        vmovupd %ymm0, (%rax)
        addq    $32, %rax
        subq    $4,  %rsi
        jmp     .Lzero_vec
.Lzero_tail:
        testq   %rsi, %rsi
        jz      .Lzero_done
.Lzero_1:
        vmovsd  %xmm0, (%rax)
        addq    $8,  %rax
        decq    %rsi
        jnz     .Lzero_1
.Lzero_done:

        /* -----------------------------------------------------------------
         * main loop over the rows of A
         * ----------------------------------------------------------------- */
.Lrow:
        testq   %rdi, %rdi
        jz      .Ldone

        /* ----- q[i] = sum_j A[i*m + j] * p[j]  (in increasing j order) --- */
        vxorpd  %xmm1, %xmm1, %xmm1     /* accumulator            */
        movq    %r15, %rax              /* A row pointer          */
        movq    %r13, %r10              /* p pointer              */
        movq    %rbx, %rsi              /* j counter              */
.Lmul:
        vmovsd  (%rax), %xmm2           /* a = A[i][j]            */
        vmulsd  (%r10), %xmm2, %xmm2    /* a * p[j]               */
        vaddsd  %xmm2,  %xmm1, %xmm1    /* acc += a * p[j]        */
        addq    $8, %rax
        addq    $8, %r10
        decq    %rsi
        jnz     .Lmul
        vmovsd  %xmm1, (%r8)            /* q[i] = acc             */
        addq    $8, %r8

        /* ----- s[j] += r[i] * A[i*m + j]  (elementwise, vectorised) ------ */
        vbroadcastsd (%r14), %ymm3      /* vec = [r_i,r_i,r_i,r_i] */
        movq    %r15, %rax
        movq    %r12, %r10
        movq    %rbx, %rsi
.Ls_vec:
        cmpq    $4, %rsi
        jb      .Ls_tail
        vmovupd (%rax), %ymm1           /* a = A[i][j..j+3]       */
        vmulpd  %ymm3,  %ymm1, %ymm1    /* r[i] * a               */
        vaddpd  (%r10), %ymm1, %ymm1    /* s[..] + r[i]*a         */
        vmovupd %ymm1,  (%r10)
        addq    $32, %rax
        addq    $32, %r10
        subq    $4,  %rsi
        jmp     .Ls_vec
.Ls_tail:
        testq   %rsi, %rsi
        jz      .Lnext
.Ls_1:
        vmovsd  (%rax), %xmm1           /* a = A[i][j]            */
        vmulsd  %xmm3,  %xmm1, %xmm1    /* r[i] * a               */
        vaddsd  (%r10), %xmm1, %xmm1    /* s[j] + r[i]*a          */
        vmovsd  %xmm1,  (%r10)
        addq    $8, %rax
        addq    $8, %r10
        decq    %rsi
        jnz     .Ls_1

.Lnext:
        leaq    (%r15,%rbx,8), %r15     /* next row of A          */
        addq    $8,  %r14               /* next element of r      */
        decq    %rdi
        jmp     .Lrow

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
