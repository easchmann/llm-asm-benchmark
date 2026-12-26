/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is an n x m matrix stored row-major: element (i,j) = A[i*m + j].
 * s and p have m elements, q and r have n elements.
 *
 * System V AMD64 ABI:
 *   rdi = m , rsi = n , rdx = A , rcx = s , r8 = q , r9 = p ,
 *   8(%rsp) at function entry = r  (7th argument).
 *
 * Algorithm / register map
 *   r12 = m >> 2        number of 4-column AVX blocks
 *   r13 = m & 3         number of scalar tail columns
 *   rbx = r cursor, r8 = q cursor, rdx = A row cursor
 *   rcx = s base, r9 = p base, rdi = m, rsi = row counter
 *
 * Each A element is loaded only once per row and used both for the
 * streaming update of s[j] and for the dot product into q[i].
 * The dot product uses two vector accumulators so the latency of the
 * "add to accumulator" chain does not dominate the loads/stores.
 *
 * GNU as, AT&T syntax, x86-64 Linux.  Uses SSE2/AVX/AVX2 only.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function
bicg:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14

        movq    40(%rsp), %rbx          /* rbx = r (7th argument)  */

        movq    %rdi, %r12
        shrq    $2, %r12                /* r12 = m >> 2            */
        movq    %rdi, %r13
        andq    $3, %r13                /* r13 = m & 3             */

        /* ----------------------------------------------------- */
        /*  s[i] = 0.0 , i = 0 .. m-1                             */
        /* ----------------------------------------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %rcx, %r10              /* s cursor                */
        movq    %r12, %rax
        testq   %rax, %rax
        je      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
        decq    %rax
        jne     .Lzero_vec
.Lzero_tail:
        movq    %r13, %rax
        testq   %rax, %rax
        je      .Lzero_done
.Lzero_scal:
        vmovsd  %xmm0, (%r10)
        addq    $8, %r10
        decq    %rax
        jne     .Lzero_scal
.Lzero_done:

        testq   %rsi, %rsi
        je      .Lexit

        /* ----------------------------------------------------- */
        /*  main loop over rows i = 0 .. n-1                      */
        /* ----------------------------------------------------- */
        .p2align 4
.Lrow:
        movq    %rdx, %r10              /* A row cursor            */
        movq    %r9,  %r11              /* p cursor                */
        movq    %rcx, %r14              /* s cursor                */
        vbroadcastsd (%rbx), %ymm5      /* ymm5 = r[i] (all lanes) */
        vxorpd  %ymm3, %ymm3, %ymm3     /* dot-product acc 0       */
        vxorpd  %ymm6, %ymm6, %ymm6     /* dot-product acc 1       */

        movq    %r12, %rax              /* # of 4-column blocks    */
        testq   %rax, %rax
        je      .Lcombine

        /* peel a single block when the block count is odd       */
        testb   $1, %al
        je      .Lpairs

        vmovupd (%r10), %ymm0           /* A[j..j+3]               */
        vmovupd (%r11), %ymm4           /* p[j..j+3]               */
        vmulpd  %ymm4, %ymm0, %ymm1     /* A * p                   */
        vaddpd  %ymm1, %ymm3, %ymm3     /* acc0 += A * p           */
        vmulpd  %ymm5, %ymm0, %ymm1     /* r[i] * A                */
        vaddpd  (%r14), %ymm1, %ymm2    /* s[j..j+3] + r[i]*A      */
        vmovupd %ymm2, (%r14)
        addq    $32, %r10
        addq    $32, %r11
        addq    $32, %r14
        decq    %rax

.Lpairs:
        shrq    %rax                    /* # of 8-column groups    */
        je      .Lcombine
        .p2align 4
.Lpair_loop:
        vmovupd (%r10), %ymm0
        vmovupd (%r11), %ymm4
        vmulpd  %ymm4, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm3, %ymm3     /* acc0 += A * p           */
        vmulpd  %ymm5, %ymm0, %ymm1
        vaddpd  (%r14), %ymm1, %ymm2
        vmovupd %ymm2, (%r14)

        vmovupd 32(%r10), %ymm0
        vmovupd 32(%r11), %ymm4
        vmulpd  %ymm4, %ymm0, %ymm1
        vaddpd  %ymm1, %ymm6, %ymm6     /* acc1 += A * p           */
        vmulpd  %ymm5, %ymm0, %ymm1
        vaddpd  32(%r14), %ymm1, %ymm2
        vmovupd %ymm2, 32(%r14)

        addq    $64, %r10
        addq    $64, %r11
        addq    $64, %r14
        decq    %rax
        jne     .Lpair_loop

.Lcombine:
        vaddpd  %ymm6, %ymm3, %ymm3     /* fold the two accumulators */

        /* ----------------------------------------------------- */
        /*  scalar tail: m & 3 remaining columns                  */
        /* ----------------------------------------------------- */
.Lscalar:
        movq    %r13, %rax
        testq   %rax, %rax
        je      .Lsum
.Lscal_loop:
        vmovsd  (%r10), %xmm0           /* A[j]                    */
        vmovsd  (%r11), %xmm4           /* p[j]                    */
        vmulsd  %xmm4, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm3, %xmm3     /* acc += A[j] * p[j]      */
        vmulsd  %xmm5, %xmm0, %xmm1     /* xmm5 low lane = r[i]    */
        vaddsd  (%r14), %xmm1, %xmm2
        vmovsd  %xmm2, (%r14)           /* s[j] += r[i] * A[j]     */
        addq    $8, %r10
        addq    $8, %r11
        addq    $8, %r14
        decq    %rax
        jne     .Lscal_loop

        /* ----------------------------------------------------- */
        /*  horizontal reduction of the dot product, store q[i]   */
        /* ----------------------------------------------------- */
.Lsum:
        vextractf128 $1, %ymm3, %xmm1   /* xmm1 = lanes 2,3        */
        vaddpd  %xmm1, %xmm3, %xmm3     /* [a+c, b+d]              */
        vpermilpd $1, %xmm3, %xmm1      /* [b+d, a+c]              */
        vaddsd  %xmm1, %xmm3, %xmm3     /* a+b+c+d                 */
        vmovsd  %xmm3, (%r8)            /* q[i] = ...              */

        /* next row */
        addq    $8, %r8                 /* q++                     */
        addq    $8, %rbx                /* r++                     */
        leaq    (%rdx,%rdi,8), %rdx     /* A += m                  */
        decq    %rsi
        jne     .Lrow

.Lexit:
        vzeroupper
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
