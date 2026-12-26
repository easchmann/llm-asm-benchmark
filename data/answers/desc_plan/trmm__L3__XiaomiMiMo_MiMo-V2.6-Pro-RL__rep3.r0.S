/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A : m x m, row-major, unit lower triangular.  Only A(k,i) with k > i is
 *     read (the diagonal is implicitly 1, everything else is ignored).
 * B : m x n, row-major, overwritten in place with  alpha * (A^T) * B.
 *
 * Since A is unit lower triangular,
 *      (A^T B)(i,j) = B(i,j) + sum_{k=i+1..m-1} A(k,i) * B(k,j),
 * so output row i is a weighted sum of input rows i..m-1 of B with the
 * weights taken from column i of A.  Rows are processed in increasing i,
 * which makes the in-place update safe.
 *
 * x86-64, System V AMD64 ABI, GNU assembler (AT&T), AVX/AVX2, no calls.
 *
 * Register use:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B (arguments)
 *   r12 = 8*n (B row stride), r13 = 8*m (A column stride)
 *   r14 = n>>3 (# of 8-column blocks), rbx = n&3 (# scalar tail columns)
 *   rsi = (n>>2)&1 (1 => one extra 4-column chunk is needed)
 *   r8  = m-i, rbp = &B(i,0), r15 = &A(i+1,i)
 *   r10 = &B(i,j) (running column pointer of the current row)
 *   r9  = &B(k,j), r11 = &A(k,i), rax/rdi = k counters
 *   ymm12 = alpha broadcast, xmm13 = alpha scalar
 */

        .text
        .globl  trmm
        .type   trmm, @function
        .p2align 4
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $8, %rsp              /* scratch slot for alpha            */

        testq   %rdi, %rdi
        jle     .Ldone                /* m <= 0 : nothing to do            */

        vmovsd  %xmm0, (%rsp)         /* spill alpha once                  */
        vbroadcastsd (%rsp), %ymm12   /* ymm12 = [a a a a]                 */
        vmovsd  (%rsp), %xmm13        /* xmm13 = alpha (scalar copy)       */

        movq    %rsi, %r12
        shlq    $3, %r12              /* r12 = 8*n = row stride of B       */
        movq    %rdi, %r13
        shlq    $3, %r13              /* r13 = 8*m = column stride of A    */
        movq    %rsi, %rbx
        andq    $3, %rbx              /* rbx = n&3 = # scalar tail columns */
        movq    %rsi, %r14
        shrq    $3, %r14              /* r14 = n>>3 = # 8-column blocks    */
        movq    %rsi, %rax
        shrq    $2, %rax
        andl    $1, %eax              /* 1 iff a 4-column chunk is needed  */
        movl    %eax, %esi            /* rsi = has4 flag (0/1)             */
        movq    %rdi, %r8             /* r8  = m - i                       */
        movq    %rcx, %rbp            /* rbp = &B(i,0)                     */
        leaq    (%rdx,%r13), %r15     /* r15 = &A(i+1,i)  for i = 0        */

/* ====================== row loop, i = 0 .. m-1 ===================== */
.Lrow:
        movq    %rbp, %r10            /* r10 = &B(i,j), j = 0              */
        movq    %r14, %rdi            /* 8-column blocks left in this row  */

/* -------- main kernel : 8 columns at a time (2 x ymm) -------------- */
        testq   %rdi, %rdi
        je      .Lno8
.Lblk8:
        vmovupd (%r10), %ymm0         /* acc0 = B(i, j   .. j+3)           */
        vmovupd 32(%r10), %ymm1       /* acc1 = B(i, j+4 .. j+7)           */
        leaq    (%r10,%r12), %r9      /* r9  = &B(i+1,j)                   */
        movq    %r15, %r11            /* r11 = &A(i+1,i)                   */
        movq    %r8, %rax
        decq    %rax                  /* k count = m-1-i                   */
        jz      .Lnok8                /* zero-trip when i == m-1           */
.Lkk8:
        vbroadcastsd (%r11), %ymm4    /* ymm4 = A(k,i) x 4                 */
        vmovupd (%r9), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2   /* product is rounded, then added    */
        vaddpd  %ymm2, %ymm0, %ymm0   /* ... exactly like a scalar loop    */
        vmovupd 32(%r9), %ymm3
        vmulpd  %ymm4, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm1, %ymm1
        addq    %r13, %r11            /* next A(k+1,i), step 8*m           */
        addq    %r12, %r9             /* next B row,    step 8*n           */
        decq    %rax
        jnz     .Lkk8
.Lnok8:
        vmulpd  %ymm12, %ymm0, %ymm0  /* acc *= alpha                      */
        vmulpd  %ymm12, %ymm1, %ymm1
        vmovupd %ymm0, (%r10)         /* store the finished columns        */
        vmovupd %ymm1, 32(%r10)
        addq    $64, %r10
        decq    %rdi
        jnz     .Lblk8
.Lno8:

/* -------- optional 4-column chunk (one ymm) ----------------------- */
        testq   %rsi, %rsi
        je      .Lno4
        vmovupd (%r10), %ymm0
        leaq    (%r10,%r12), %r9
        movq    %r15, %r11
        movq    %r8, %rax
        decq    %rax
        jz      .Lnok4
.Lkk4:
        vbroadcastsd (%r11), %ymm4
        vmovupd (%r9), %ymm2
        vmulpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r13, %r11
        addq    %r12, %r9
        decq    %rax
        jnz     .Lkk4
.Lnok4:
        vmulpd  %ymm12, %ymm0, %ymm0
        vmovupd %ymm0, (%r10)
        addq    $32, %r10
.Lno4:

/* -------- scalar tail : n&3 remaining columns --------------------- */
        movq    %rbx, %rax            /* column counter for the tail       */
        testq   %rax, %rax
        jz      .Lnotail
.Ltail:
        movsd   (%r10), %xmm0         /* acc = B(i,j)                      */
        leaq    (%r10,%r12), %r9      /* r9 = &B(i+1,j)                    */
        movq    %r15, %r11            /* r11 = &A(i+1,i)                   */
        movq    %r8, %rdi             /* rdi is scratch here               */
        decq    %rdi
        jz      .Lnotk
.Lktail:
        movsd   (%r11), %xmm1
        mulsd   (%r9), %xmm1
        addsd   %xmm1, %xmm0
        addq    %r13, %r11
        addq    %r12, %r9
        decq    %rdi
        jnz     .Lktail
.Lnotk:
        mulsd   %xmm13, %xmm0         /* acc *= alpha                      */
        movsd   %xmm0, (%r10)
        addq    $8, %r10
        decq    %rax
        jnz     .Ltail
.Lnotail:

/* -------- advance to the next row --------------------------------- */
        addq    %r12, %rbp            /* &B(i+1,0)                         */
        leaq    8(%r15,%r13), %r15    /* &A(i+2,i+1)  = old + 8*m + 8      */
        decq    %r8
        jnz     .Lrow

        .p2align 4
.Ldone:
        vzeroupper
        addq    $8, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
