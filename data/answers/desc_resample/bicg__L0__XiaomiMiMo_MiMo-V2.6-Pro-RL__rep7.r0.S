/*
 * bicg(m, n, A, s, q, p, r)
 *
 * System V AMD64 ABI:
 *   rdi = m   (long)
 *   rsi = n   (long)
 *   rdx = A   (const double *, n x m, row major)
 *   rcx = s   (double *, m)
 *   r8  = q   (double *, n)
 *   r9  = p   (const double *, m)
 *   8(%rsp) = r (const double *, n)   <- 7th argument
 *
 * A is stored row major: element (i,j) is A[i*m + j].
 *
 * For every row i the elements of s are updated lane-wise (bit-identical to
 * the scalar code), and q[i] is the dot product of the row with p, computed
 * with a vector accumulator and a horizontal reduction at the end.
 */

        .text
        .globl  bicg
        .type   bicg, @function
bicg:
        /* arg 7 lives at 8(%rsp) while no register has been pushed yet */
        movq    8(%rsp), %r12          /* r12 = r                */

        pushq   %rbx
        pushq   %rbp
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rcx, %rbx             /* rbx = s                */
        movq    %r9,  %rbp             /* rbp = p                */
        movq    %r8,  %r14             /* r14 = q                */
        movq    %rdx, %r13             /* r13 = A row pointer    */
        movq    %rdi, %r15             /* r15 = m                */
        movq    %rsi, %rdi             /* rdi = n                */

        /* ---------------------------------------------------------- */
        /* s[0 .. m-1] = 0.0                                          */
        /* ---------------------------------------------------------- */
        vpxor   %xmm0, %xmm0, %xmm0    /* zero vector (upper bits 0) */
        movq    %rbx, %rdx             /* running pointer over s     */
        movq    %r15, %rcx             /* remaining count = m        */
        jmp     .Lzero_test
        .p2align 4
.Lzero_vec:
        vmovupd %ymm0, (%rdx)
        addq    $32, %rdx
        subq    $4, %rcx
.Lzero_test:
        cmpq    $4, %rcx
        jae     .Lzero_vec

        testq   %rcx, %rcx
        jz      .Lzero_done
        .p2align 4
.Lzero_tail:
        vmovsd  %xmm0, (%rdx)
        addq    $8,  %rdx
        decq    %rcx
        jnz     .Lzero_tail
.Lzero_done:

        /* ---------------------------------------------------------- */
        /* main loop over the n rows of A                             */
        /*  rsi = i,  rax = j,  rcx = loop counter                     */
        /* ---------------------------------------------------------- */
        xorl    %esi, %esi
        .p2align 4
.Lrow:
        vbroadcastsd (%r12,%rsi,8), %ymm1   /* ymm1 = r[i] in 4 lanes */
        vxorpd  %ymm2, %ymm2, %ymm2         /* q accumulator (lane)   */

        movq    %r15, %rcx
        andq    $-4, %rcx                   /* rcx = m & ~3           */
        xorl    %eax, %eax                  /* j = 0                  */
        testq   %rcx, %rcx
        jz      .Lvec_done

        .p2align 4
.Lvec:
        vmovupd (%r13,%rax,8), %ymm0        /* A[i][j..j+3]          */
        vmulpd  %ymm1, %ymm0, %ymm5         /* r[i] * A[i][j..j+3]  */
        vmovupd (%rbx,%rax,8), %ymm3        /* s[j..j+3]            */
        vaddpd  %ymm5, %ymm3, %ymm3
        vmovupd %ymm3, (%rbx,%rax,8)        /* s[j..j+3] updated    */
        vmovupd (%rbp,%rax,8), %ymm4        /* p[j..j+3]            */
        vmulpd  %ymm4, %ymm0, %ymm4         /* A * p                */
        vaddpd  %ymm4, %ymm2, %ymm2         /* q acc +=              */
        addq    $4, %rax
        subq    $4, %rcx
        jnz     .Lvec
.Lvec_done:

        /* scalar remainder: j = m & 3 elements                      */
        movq    %r15, %rcx
        subq    %rax, %rcx                  /* remaining = m - (m&~3) */
        jz      .Lsca_done
        .p2align 4
.Lsca:
        vmovsd  (%r13,%rax,8), %xmm0        /* A[i][j]               */
        vmovsd  (%rbx,%rax,8), %xmm3        /* s[j]                  */
        vmulsd  %xmm1, %xmm0, %xmm5         /* r[i] * A[i][j]        */
        vaddsd  %xmm5, %xmm3, %xmm3
        vmovsd  %xmm3, (%rbx,%rax,8)        /* s[j] updated          */
        vmovsd  (%rbp,%rax,8), %xmm4        /* p[j]                  */
        vmulsd  %xmm4, %xmm0, %xmm5         /* A[i][j] * p[j]        */
        vaddsd  %xmm5, %xmm2, %xmm2         /* q acc +=              */
        incq    %rax
        decq    %rcx
        jnz     .Lsca
.Lsca_done:

        /* horizontal sum of the 4 (plus tail) lanes -> q[i]          */
        vextractf128 $1, %ymm2, %xmm3
        vaddpd  %xmm2, %xmm3, %xmm3         /* [b0+b2, b1+b3]        */
        vpermilpd $1, %xmm3, %xmm2          /* [b1+b3, b0+b2]        */
        vaddsd  %xmm2, %xmm3, %xmm3         /* total                 */
        vmovsd  %xmm3, (%r14,%rsi,8)        /* q[i] = total          */

        /* next row                                                     */
        leaq    (%r13,%r15,8), %r13         /* A pointer += m*8       */
        incq    %rsi                        /* i++                    */
        cmpq    %rdi, %rsi                  /* continue while i < n   */
        jb      .Lrow

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %rbp
        popq    %rbx
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
