/*
 * trmv.S
 *
 * void trmv(long n, const double *L, const double *x, double *y)
 *
 * y = L * x, where L is an n x n lower-triangular matrix stored row-major:
 * element (i, j) lives at L[i*n + j] and only entries with j <= i are read.
 *
 * Per row i this is a dot product of length i+1:
 *     y[i] = sum_{j=0..i} L[i*n + j] * x[j]
 *
 * Implementation notes:
 *   - GNU assembler, AT&T syntax, System V AMD64 ABI (Linux).
 *   - Row i is computed as a 256-bit AVX dot product (two independent
 *     accumulator chains, 8 doubles per iteration), then a 128-bit
 *     horizontal reduction, then a scalar loop for the 0..3 leftover
 *     elements.  No FMA, no AVX-512, no external calls.
 *   - All vector loads use unaligned-capable instructions and never touch
 *     memory outside the current row of L / current prefix of x, so the
 *     garbage above the diagonal is never read.  y is only written.
 */

        .text
        .p2align 4
        .globl  trmv
        .type   trmv, @function

/*
 * Register map (all caller-saved, no stack frame needed):
 *   rdi   n                (inside loop: remaining-element counter)
 *   rsi   walking pointer into the current row of L
 *   rdx   x base pointer
 *   rcx   walking pointer into y
 *   rax   walking pointer into x
 *   r8    start address of the current row of L
 *   r9    m = i+1, number of elements of the current row
 *   r10   8*n, row stride in bytes
 *   r11   number of rows remaining
 *   ymm0/ymm1   dot-product accumulators
 *   ymm2/ymm3   temporaries
 */
trmv:
        movq    %rdi, %r10              /* r10 = 8*n : row stride in bytes   */
        shlq    $3, %r10
        movq    %rdi, %r11              /* r11 = number of rows to compute   */
        movq    %rsi, %r8               /* r8  = L : start of row 0          */
        movl    $1, %r9d                /* r9  = 1 : row 0 has one element   */
        testq   %r11, %r11
        jz      .Ldone                  /* defensive; spec guarantees n >= 1 */

.Lrow_loop:
        /* ---- dot product of length r9 between row (r8) and x ---------- */
        movq    %r8, %rsi               /* rsi walks L[i*n .. i*n+i]         */
        movq    %rdx, %rax              /* rax walks x[0 .. i]               */
        vpxor   %xmm0, %xmm0, %xmm0     /* accumulator A = 0                 */
        vpxor   %xmm1, %xmm1, %xmm1     /* accumulator B = 0                 */
        movq    %r9, %rdi               /* rdi = elements left in this row   */

.Lvec8:                                 /* ---- 8 doubles per iteration ---- */
        cmpq    $8, %rdi
        jb      .Lvec4
        vmovupd  (%rsi), %ymm2
        vmulpd   (%rax), %ymm2, %ymm2
        vmovupd 32(%rsi), %ymm3
        vmulpd   32(%rax), %ymm3, %ymm3
        vaddpd   %ymm2, %ymm0, %ymm0
        vaddpd   %ymm3, %ymm1, %ymm1
        addq    $64, %rsi
        addq    $64, %rax
        subq    $8, %rdi
        jmp     .Lvec8

.Lvec4:                                 /* ---- one last block of 4 doubles - */
        cmpq    $4, %rdi
        jb      .Lreduce
        vmovupd (%rsi), %ymm2
        vmulpd  (%rax), %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    $32, %rsi
        addq    $32, %rax
        subq    $4, %rdi
                                        /* falls through with 0..3 left      */
.Lreduce:                               /* ---- 8 lanes -> one scalar ------- */
        vaddpd   %ymm1, %ymm0, %ymm0    /* combine the two accumulators      */
        vextractf128 $1, %ymm0, %xmm2
        vaddpd   %xmm2, %xmm0, %xmm0    /* pair the four lanes               */
        vhaddpd  %xmm0, %xmm0, %xmm0    /* low qword = full vector sum       */

.Ltail:                                 /* ---- 0..3 remaining doubles ------ */
        testq   %rdi, %rdi
        jz      .Lstore
.Ltail_loop:
        vmovsd  (%rsi), %xmm2
        vmulsd  (%rax), %xmm2, %xmm2
        vaddsd  %xmm2, %xmm0, %xmm0
        addq    $8, %rsi
        addq    $8, %rax
        decq    %rdi
        jne     .Ltail_loop

.Lstore:
        vmovsd  %xmm0, (%rcx)           /* store y[i]                        */
        addq    $8, %rcx                /* advance to next y element         */
        incq    %r9                     /* next row is one element longer    */
        addq    %r10, %r8               /* next row start                    */
        decq    %r11
        jne     .Lrow_loop

.Ldone:
        vzeroupper
        ret

        .size   trmv, .-trmv

        .section .note.GNU-stack,"",@progbits
