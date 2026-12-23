/*
 * bicg  --  s = A^T * r,  q = A * p
 *
 * A : n x m matrix, row-major:  A(i,j) = A[i*m + j]
 * s : m elements   p : m elements   q : n elements   r : n elements
 *
 *   s[j] = sum_i A(i,j) * r[i]     (j = 0 .. m-1)
 *   q[i] = sum_j A(i,j) * p[j]     (i = 0 .. n-1)
 *
 * SysV AMD64:  rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p,
 *              8(%rsp) = r
 *
 * Algorithm: one fused pass over the rows of A.  For each row i
 *   q[i] = dot( A(i,*), p )          (dot product)
 *   s(*) += A(i,*) * r[i]            (axpy)
 * Columns are processed 4 at a time with AVX; the 0-3 column remainder is
 * handled with 2-wide (SSE width) and 1-wide code.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        movq    8(%rsp), %r10           /* r pointer                   */
        pushq   %rbx
        movq    %rdi, %rbx              /* rbx = m                     */

        /* ---- s is a write-only output: zero it first (m doubles) ---- */
        vpxor   %ymm0, %ymm0, %ymm0
        movq    %rcx, %rdi              /* cursor into s               */
        movq    %rbx, %rax
        shrq    $2, %rax                /* m / 4                       */
        testq   %rax, %rax
        je      .Lzero_one
.Lzero_vec:
        vmovupd %ymm0, (%rdi)
        addq    $32, %rdi
        decq    %rax
        jne     .Lzero_vec
.Lzero_one:
        movq    %rbx, %rax
        andq    $3, %rax                /* m & 3                       */
        je      .Lzero_end
.Lzero_tail:
        vmovsd  %xmm0, (%rdi)
        addq    $8, %rdi
        decq    %rax
        jne     .Lzero_tail
.Lzero_end:

        movq    %rbx, %r11
        andq    $-4, %r11               /* r11 = m & ~3                */

        testq   %rsi, %rsi
        je      .Ldone

        /* ====================== row loop ====================== */
.Lrow:
        vbroadcastsd (%r10), %ymm4      /* ymm4 = r[i]                 */
        vpxor   %ymm6, %ymm6, %ymm6     /* 4-wide dot accumulator      */
        vpxor   %ymm7, %ymm7, %ymm7     /* tail dot accumulator        */
        xorl    %eax, %eax              /* column index j              */
        testq   %r11, %r11
        je      .Ltail

        /* 4 columns per iteration */
.Lv4:
        vmovupd (%rdx,%rax,8), %ymm0    /* A(i,j..j+3)                 */
        vmovupd (%r9,%rax,8),  %ymm1    /* p(j..j+3)                   */
        vmovupd (%rcx,%rax,8), %ymm2    /* s(j..j+3)                   */
        vmulpd  %ymm1, %ymm0, %ymm3     /* A * p                       */
        vaddpd  %ymm3, %ymm6, %ymm6     /* accumulate q[i] partial     */
        vmulpd  %ymm4, %ymm0, %ymm3     /* A * r[i]                    */
        vaddpd  %ymm3, %ymm2, %ymm3     /* s(new) = s(old) + A*r[i]    */
        vmovupd %ymm3, (%rcx,%rax,8)
        addq    $4, %rax
        cmpq    %r11, %rax
        jb      .Lv4

        /* remaining columns: 0..3 */
.Ltail:
        cmpq    %rbx, %rax
        jae     .Lreduce
        movq    %rbx, %rdi
        subq    %rax, %rdi              /* columns left                */
        cmpq    $2, %rdi
        jb      .Ltail_1

        /* 2 columns */
        vmovupd (%rdx,%rax,8), %xmm0
        vmovupd (%r9,%rax,8),  %xmm1
        vmovupd (%rcx,%rax,8), %xmm2
        vmulpd  %xmm1, %xmm0, %xmm3
        vaddpd  %xmm3, %xmm7, %xmm7
        vmulpd  %xmm4, %xmm0, %xmm3
        vaddpd  %xmm3, %xmm2, %xmm3
        vmovupd %xmm3, (%rcx,%rax,8)
        addq    $2, %rax

        /* 1 column */
.Ltail_1:
        cmpq    %rbx, %rax
        jae     .Lreduce
        vmovsd  (%rdx,%rax,8), %xmm0
        vmovsd  (%r9,%rax,8),  %xmm1
        vmovsd  (%rcx,%rax,8), %xmm2
        vmulsd  %xmm1, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm7, %xmm7
        vmulsd  %xmm4, %xmm0, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm3
        vmovsd  %xmm3, (%rcx,%rax,8)

        /* horizontal sum of the dot product -> q[i] */
.Lreduce:
        vaddpd      %ymm7, %ymm6, %ymm6
        vextractf128 $1, %ymm6, %xmm5
        vaddpd      %xmm6, %xmm5, %xmm6
        vpermilpd   $1, %xmm6, %xmm5
        vaddsd      %xmm5, %xmm6, %xmm6
        vmovsd      %xmm6, (%r8)        /* q[i]                        */

        leaq    (%rdx,%rbx,8), %rdx     /* A += m elements (next row)  */
        addq    $8, %r8                 /* q++                         */
        addq    $8, %r10                /* r++                         */
        decq    %rsi
        jne     .Lrow

.Ldone:
        vzeroupper
        popq    %rbx
        ret

        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
