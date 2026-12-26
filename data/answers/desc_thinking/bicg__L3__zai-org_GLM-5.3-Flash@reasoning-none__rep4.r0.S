/* call-id: 992475 */
/*
 * void bicg(long m, long n, const double *A, double *s,
 *           double *q, const double *p, const double *r)
 *
 * A is an n x m matrix stored row-major: element (i,j) at A[i*m + j].
 *
 *   q[i] = sum_j A[i*m+j] * p[j]        ( q = A * p   )
 *   s[j] = sum_i A[i*m+j] * r[i]        ( s = A^T * r )
 *
 * Both results are produced with a single sweep over the rows of A:
 * for each row i the same row data is used to accumulate the dot
 * product with p into q[i] and to update every element of s with
 * s[j] += A[i*m+j] * r[i]  (the s accumulation order over the rows
 * matches the definition of A^T * r exactly).
 *
 * Each row is processed in blocks of 8 doubles (two 4-double ymm
 * chunks with two dot-product accumulators), followed by one extra
 * 4-double chunk when m % 8 >= 4, followed by at most 3 scalar
 * doubles.  s[] is zeroed up front in 32-byte stores plus scalars.
 *
 * Only SSE2/AVX instructions are used (no AVX-512, no FMA), no calls.
 *
 * Entry state (System V AMD64):
 *   %rdi = m   %rsi = n   %rdx = A   %rcx = s   %r8 = q   %r9 = p
 *   8(%rsp) = r                    (7th argument on the stack)
 *
 * Register use:
 *   %rax = r vector moving pointer     %rbx = bytes of full 8-double part
 *   %rcx = s base                      %rdx = base of current A row
 *   %rsi = one past the end of A       %r8  = q moving pointer
 *   %r9  = p base                      %r10 = byte offset within row
 *   %r11 = row stride in bytes (8*m)   %rdi = scratch
 *   ymm0-3 scratch, ymm4/ymm5 dot accumulators, ymm6 broadcast r[i],
 *   xmm7 scalar dot accumulator.
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        movq    8(%rsp), %rax           /* %rax = r (7th arg, on the stack)    */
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
        testq       $32, %r11           /* bit2 of m <=> (m % 8) >= 4          */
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
        /* q[i] = horizontal sum of both accumulators plus the scalar part   */
        vaddpd      %ymm5, %ymm4, %ymm4
        vaddsd      %xmm7, %xmm4, %xmm4
        vextractf128 $1, %ymm4, %xmm1
        vaddpd      %xmm1, %xmm4, %xmm4
        vhaddpd     %xmm4, %xmm4, %xmm4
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
