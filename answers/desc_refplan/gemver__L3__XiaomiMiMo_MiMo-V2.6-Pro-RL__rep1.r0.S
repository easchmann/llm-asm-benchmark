/* gemver(n, alpha, beta, A, u1, v1, u2, v2, w, x, y, z)  --  x86-64, System V,
 * GNU assembler, AT&T syntax.  Uses SSE2/AVX/AVX2 only.
 *
 * 1) A  += u1*v1' + u2*v2'
 * 2) x  += beta * A^T * y      (with the updated A)
 * 3) x  += z
 * 4) w  += alpha * A * x       (with the updated A and the updated x)
 */

        .text
        .p2align 4
        .globl  gemver
        .type   gemver, @function
gemver:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* stack args are now at: w:48(%rsp) x:56(%rsp) y:64(%rsp) z:72(%rsp) */
        movq    48(%rsp), %r10          /* w */
        movq    56(%rsp), %r11          /* x */
        movq    64(%rsp), %rbx          /* y */
        movq    72(%rsp), %r12          /* z */

        /* xmm0 = alpha, xmm1 = beta (kept untouched)     */
        /* rdi  = n                                         */
        movq    %rdi, %r15
        andq    $-4, %r15               /* r15 = n & ~3 (vector bound) */

/* =====================================================================
   Phase 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
   ===================================================================== */
        movq    %rsi, %r13              /* r13 = current row of A */
        xorl    %r14d, %r14d            /* i = 0 */

.Lrow1:
        cmpq    %rdi, %r14
        jge     .Lend1

        vbroadcastsd (%rdx,%r14,8), %ymm4      /* ymm4 = u1[i] */
        vbroadcastsd (%r8,%r14,8), %ymm5       /* ymm5 = u2[i] */

        xorl    %eax, %eax
        testq   %r15, %r15
        jle     .Ltail1

.Lvec1:
        vmovupd (%r13,%rax,8), %ymm2           /* A[i][j..]        */
        vmovupd (%rcx,%rax,8), %ymm3           /* v1[j..]          */
        vmulpd  %ymm4, %ymm3, %ymm3            /* u1[i]*v1[j..]    */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd (%r9,%rax,8), %ymm3            /* v2[j..]          */
        vmulpd  %ymm5, %ymm3, %ymm3            /* u2[i]*v2[j..]    */
        vaddpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)

        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec1

.Ltail1:
        movq    %r15, %rax

.Ls1:
        cmpq    %rdi, %rax
        jge     .Lnext1

        vmovsd  (%r13,%rax,8), %xmm2           /* A[i][j]   */
        vmovsd  (%rcx,%rax,8), %xmm3           /* v1[j]     */
        vmulsd  %xmm4, %xmm3, %xmm3            /* u1[i]*v1[j] */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  (%r9,%rax,8), %xmm3            /* v2[j]     */
        vmulsd  %xmm5, %xmm3, %xmm3            /* u2[i]*v2[j] */
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)

        addq    $1, %rax
        jmp     .Ls1

.Lnext1:
        leaq    (%r13,%rdi,8), %r13            /* next row of A */
        incq    %r14
        jmp     .Lrow1

.Lend1:

/* =====================================================================
   Phase 2:  x += beta * A^T * y      (row outer-product form)
   ===================================================================== */
        movq    %rsi, %r13                      /* r13 = current row of A */
        xorl    %r14d, %r14d                    /* r = n0 */

.Lrow2:
        cmpq    %rdi, %r14
        jge     .Lend2

        vmovsd  (%rbx,%r14,8), %xmm2            /* y[r]          */
        vmulsd  %xmm1, %xmm2, %xmm2             /* beta * y[r]   */
        vbroadcastsd %xmm2, %ymm2               /* t broadcast   */

        xorl    %eax, %eax
        testq   %r15, %r15
        jle     .Ltail2

.Lvec2:
        vmovupd (%r11,%rax,8), %ymm3            /* x[c..]         */
        vmovupd (%r13,%rax,8), %ymm4            /* A[r][c..]      */
        vmulpd  %ymm2, %ymm4, %ymm4             /* t * A          */
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rax,8)

        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec2

.Ltail2:
        movq    %r15, %rax

.Ls2:
        cmpq    %rdi, %rax
        jge     .Lnext2

        vmovsd  (%r11,%rax,8), %xmm3            /* x[c]        */
        vmovsd  (%r13,%rax,8), %xmm4            /* A[r][c]     */
        vmulsd  %xmm2, %xmm4, %xmm4             /* t * A[r][c] */
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)

        addq    $1, %rax
        jmp     .Ls2

.Lnext2:
        leaq    (%r13,%rdi,8), %r13
        incq    %r14
        jmp     .Lrow2

.Lend2:

/* =====================================================================
   Phase 3:  x += z
   ===================================================================== */
        xorl    %eax, %eax
        testq   %r15, %r15
        jle     .Ltail3

.Lvec3:
        vmovupd (%r12,%rax,8), %ymm2            /* z[c..] */
        vmovupd (%r11,%rax,8), %ymm3            /* x[c..] */
        vaddpd  %ymm2, %ymm3, %ymm3
        vmovupd %ymm3, (%r11,%rax,8)

        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec3

.Ltail3:
        movq    %r15, %rax

.Ls3:
        cmpq    %rdi, %rax
        jge     .Lend3

        vmovsd  (%r12,%rax,8), %xmm2            /* z[c] */
        vmovsd  (%r11,%rax,8), %xmm3            /* x[c] */
        vaddsd  %xmm2, %xmm3, %xmm3
        vmovsd  %xmm3, (%r11,%rax,8)

        addq    $1, %rax
        jmp     .Ls3

.Lend3:

/* =====================================================================
   Phase 4:  w += alpha * A * x        (with the updated A and x)
   ===================================================================== */
        movq    %rsi, %r13                      /* r13 = current row of A */
        xorl    %r14d, %r14d                    /* i = 0 */

.Lrow4:
        cmpq    %rdi, %r14
        jge     .Lend4

        vxorpd  %ymm4, %ymm4, %ymm4             /* vector accumulator */
        xorl    %eax, %eax
        testq   %r15, %r15
        jle     .Ltail4

.Lvec4:
        vmovupd (%r13,%rax,8), %ymm2            /* A[i][j..] */
        vmovupd (%r11,%rax,8), %ymm3            /* x[j..]    */
        vmulpd  %ymm3, %ymm2, %ymm2             /* A * x     */
        vaddpd  %ymm2, %ymm4, %ymm4

        addq    $4, %rax
        cmpq    %r15, %rax
        jl      .Lvec4

.Ltail4:
        vxorpd  %xmm5, %xmm5, %xmm5             /* scalar tail accumulator */
        movq    %r15, %rax

.Ls4:
        cmpq    %rdi, %rax
        jge     .Lreduce4

        vmovsd  (%r13,%rax,8), %xmm2            /* A[i][j] */
        vmovsd  (%r11,%rax,8), %xmm3            /* x[j]    */
        vmulsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm2, %xmm5, %xmm5

        addq    $1, %rax
        jmp     .Ls4

.Lreduce4:
        vextractf128 $1, %ymm4, %xmm6           /* [a2, a3]      */
        vaddpd  %xmm6, %xmm4, %xmm4             /* [a0+a2, a1+a3] */
        vunpckhpd %xmm4, %xmm4, %xmm6           /* high lane = a1+a3 */
        vaddsd  %xmm6, %xmm4, %xmm4             /* full sum      */
        vaddsd  %xmm5, %xmm4, %xmm4             /* + tail        */

        vmulsd  %xmm0, %xmm4, %xmm4             /* alpha * dot   */
        vmovsd  (%r10,%r14,8), %xmm2            /* w[i]          */
        vaddsd  %xmm4, %xmm2, %xmm2
        vmovsd  %xmm2, (%r10,%r14,8)

        leaq    (%r13,%rdi,8), %r13             /* next row of A */
        incq    %r14
        jmp     .Lrow4

.Lend4:
        vzeroupper

        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   gemver, .-gemver

        .section        .note.GNU-stack,"",@progbits
