/* call-id: 879669 */
/*
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r)
 *
 * A is an n x m matrix stored row-major: element (i,j) at A[i*m+j].
 *
 *   q[i] = sum_j A[i*m+j] * p[j]        ( q = A * p   )
 *   s[j] = sum_i A[i*m+j] * r[i]        ( s = A^T * r )
 *
 * One sweep over the rows of A produces both results: for row i the same
 * row data is used to accumulate a dot product with p into q[i] and to add
 * A[i*m+j]*r[i] onto s[j] for every j (the s accumulation order matches
 * the mathematical definition exactly).
 *
 * Each row is processed in blocks of 8 doubles (two 4-double ymm chunks
 * with two dot-product accumulators), then one extra 4-double chunk when
 * m % 8 >= 4, then at most 3 scalar doubles.  s[] is zeroed up front.
 *
 * IMPORTANT (bug fixed relative to the previous version): a 128-bit VEX
 * write to %xmm4 zero-extends into the upper half of %ymm4.  Therefore
 * the horizontal reduction EXTRACTS the high half of %ymm4 before the
 * first 128-bit write, and the scalar dot accumulator is added at the
 * very end.  In the previous version the "vaddsd %xmm7, %xmm4" wiped
 * ymm4[255:128] before vextractf128 could read it, silently discarding
 * half of the dot product and making every q[j] wrong.
 *
 * Only SSE2/AVX instructions are used (no AVX-512, no FMA), no calls.
 *
 * Entry state (System V AMD64):
 *   %rdi = m   %rsi = n   %rdx = A   %rcx = s   %r8 = q   %r9 = p
 *   8(%rsp) = r                    (7th argument on the stack)
 *
 * Register use:
 *   %rax = moving pointer over r        %rbx = bytes of full 8-double part
 *   %rcx = s base                       %rdx = base of current A row
 *   %rsi = one past the end of A        %r8  = moving pointer over q
 *   %r9  = p base                       %r10 = byte offset within row
 *   %r11 = row stride in bytes (8*m)    %rdi = scratch
 *   ymm0-3 scratch, ymm4/ymm5 dot accumulators, ymm6 broadcast r[i],
 *   xmm7 scalar dot accumulator, xmm1/xmm2 reduction scratch.
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    8(%rsp), %rax           /* %rax = r (7th argument, on stack)   */
        pushq   %rbx                    /* save callee-saved %rbx              */

        imulq   %rdi, %rsi              /* %rsi = m * n                        */
        salq    $3, %rsi
        addq    %rdx, %rsi              /* %rsi = one past the end of A        */
        movq    %rdi, %r11
        salq    $3, %r11                /* %r11 = row stride in bytes = 8*m    */
        movq    %r11, %rbx
        andq    $-64, %rbx              /* %rbx = bytes of full 8-double part  */

        /* ------------------------- zero s[0 .. m-1] ----------------------- */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r11, %rdi
        andq    $-32, %rdi              /* bytes covered by full 32B stores    */
        xorl    %r10d, %r10d            /* offset = 0                          */
        cmpq    %rdi, %r10
        jae     .LzeroTail
.Lzero32:
        vmovupd %ymm0, (%rcx,%r10)
        addq    $32, %r10
        cmpq    %rdi, %r10
        jb      .Lzero32
.LzeroTail:
        cmpq    %r11, %r10
        jae     .LzeroDone
.Lzero1:
        vmovsd  %xmm0, (%rcx,%r10)
        addq    $8, %r10
        cmpq    %r11, %r10
        jb      .Lzero1
.LzeroDone:

        /* main loop over the n rows of A                                    */
        cmpq    %rsi, %rdx
        je      .Ldone
.Lrow:
        vxorpd      %ymm4, %ymm4, %ymm4 /* dot product accumulator 1           */
        vxorpd      %ymm5, %ymm5, %ymm5 /* dot product accumulator 2           */
        vxorpd      %xmm7, %xmm7, %xmm7 /* scalar dot accumulator              */
        xorl        %r10d, %r10d        /* byte offset into the row            */
        vbroadcastsd (%rax), %ymm6       /* %ymm6 = r[i] in every lane          */

        cmpq        %rbx, %r10
        jae         .Lafter8
.Lblk8:                                 /* --- 8 doubles per iteration ---    */
        vmovupd     (%rdx,%r10), %ymm0  /* A[i,j .. j+3]                       */
        vmovupd     (%r9, %r10), %ymm1  /* p[j .. j+3]                         */
        vmulpd      %ymm1, %ymm0, %ymm2 /* A*p                                 */
        vaddpd      %ymm2, %ymm4, %ymm4
        vmulpd      %ymm6, %ymm0, %ymm3 /* A*r[i]                              */
        vaddpd      (%rcx,%r10), %ymm3, %ymm3
        vmovupd     %ymm3, (%rcx,%r10)  /* s[j .. j+3] += A[i,j..]*r[i]        */

        vmovupd     32(%rdx,%r10), %ymm0
        vmovupd     32(%r9,%r10),  %ymm1
        vmulpd      %ymm1, %ymm0, %ymm2
        vaddpd      %ymm2, %ymm5, %ymm5
        vmulpd      %ymm6, %ymm0, %ymm3
        vaddpd      32(%rcx,%r10), %ymm3, %ymm3
        vmovupd     %ymm3, 32(%rcx,%r10)

        addq        $64, %r10
        cmpq        %rbx, %r10
        jb          .Lblk8

.Lafter8:
        testq       $32, %r11           /* (m % 8) >= 4 <=> bit 5 of 8m set    */
        jz          .Lno4
        vmovupd     (%rdx,%r10), %ymm0
        vmovupd     (%r9,%r10),  %ymm1
        vmulpd      %ymm1, %ymm0, %ymm2
        vaddpd      %ymm2, %ymm4, %ymm4
        vmulpd      %ymm6, %ymm0, %ymm3
        vaddpd      (%rcx,%r10), %ymm3, %ymm3
        vmovupd     %ymm3, (%rcx,%r10)
        addq        $32, %r10
.Lno4:
        cmpq        %r11, %r10          /* up to 3 remaining doubles           */
        jae         .LtailDone
.Ltail:
        vmovsd      (%rdx,%r10), %xmm0  /* A[i,j]                              */
        vmovsd      (%r9,%r10),  %xmm1  /* p[j]                                */
        vmulsd      %xmm1, %xmm0, %xmm1 /* A*p                                 */
        vaddsd      %xmm1, %xmm7, %xmm7
        vmulsd      %xmm6, %xmm0, %xmm0 /* A*r[i]                              */
        vaddsd      (%rcx,%r10), %xmm0, %xmm0
        vmovsd      %xmm0, (%rcx,%r10)  /* s[j] += A[i,j]*r[i]                 */
        addq        $8, %r10
        cmpq        %r11, %r10
        jb          .Ltail
.LtailDone:
        /* q[i] = horizontal sum of both accumulators plus the scalar part.
         * A 128-bit VEX write to %xmm4 zero-extends the upper half of %ymm4,
         * so the high half is extracted BEFORE the first 128-bit write and
         * the scalar tail is added last. */
        vaddpd      %ymm5, %ymm4, %ymm4 /* [d0,d1,d2,d3] lane sums             */
        vextractf128 $1, %ymm4, %xmm1    /* xmm1 = [d2,d3], read while intact  */
        vaddpd      %xmm1, %xmm4, %xmm4 /* xmm4 = [d0+d2, d1+d3]               */
        vunpckhpd   %xmm4, %xmm4, %xmm2 /* xmm2 = [d1+d3, d1+d3]               */
        vaddpd      %xmm2, %xmm4, %xmm4 /* lane0 = full vector total           */
        vaddsd      %xmm7, %xmm4, %xmm4 /* lane0 = total + scalar tail         */
        vmovsd      %xmm4, (%r8)        /* q[i]                                */

        addq        $8, %r8             /* next q element                      */
        addq        $8, %rax            /* next r element                      */
        addq        %r11, %rdx          /* advance to next row of A            */
        cmpq        %rsi, %rdx
        jne         .Lrow
.Ldone:
        vzeroupper
        popq        %rbx
        ret
        .size   bicg, .-bicg
        .section .note.GNU-stack,"",@progbits
