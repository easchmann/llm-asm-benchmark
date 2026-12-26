/* call-id: 427179 */
/*  spmv.S -- sparse matrix (CSR format) times dense vector:  y = A * x
 *
 *  void spmv(long nrows, long ncols, const long *rowptr,
 *            const long *col, const double *val,
 *            const double *x, double *y)
 *
 *  GNU assembler, AT&T syntax, System V AMD64 ABI:
 *      rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
 *      r8  = val     r9  = x       8(%rsp) = y    (7th argument, on the stack)
 *
 *  Each row i is reduced independently:
 *      y[i] = sum_{k = rowptr[i] .. rowptr[i+1]-1} val[k] * x[col[k]]
 *  (empty rows simply store 0).  The bulk of every row is processed four
 *  non-zeros at a time: vpshufd/vpermq pack the low dword of the 64-bit
 *  column indices and vgatherdpd (AVX2) brings x[col[k..k+3]] into a
 *  ymm register, which is multiplied by val[k..k+3] and accumulated.
 *  The last 0..3 non-zeros are done with scalar AVX ops.  The dword
 *  gather requires column indices to fit in signed 32 bits (ncols < 2^31);
 *  for gigantic ncols - and on machines without AVX2 - a plain scalar
 *  SSE2 loop is used instead.  Only call-clobbered registers are used
 *  (rbx is saved/restored around `cpuid`); no functions are called.
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r11           /* r11 = y, walked row by row */

        /* gather block needs every col[k] < 2^31: test ncols < 2^31 */
        movq    %rsi, %rax
        shrq    $31, %rax
        movq    %rdx, %r10              /* r10 = current rowptr entry */
        movq    %rdi, %rsi              /* rsi = rows remaining */
        testq   %rax, %rax
        jne     .Lscalar_full           /* gigantic ncols -> scalar path */

        /* is AVX2 usable? (OS must keep YMM state).  cpuid clobbers
           rcx/rdx, so those two arguments are spilled around it. */
        pushq   %rbx
        pushq   %rcx                    /* col    */
        pushq   %rdx                    /* rowptr */
        movl    $1, %eax
        xorl    %ecx, %ecx
        cpuid                           /* ecx[27] = OSXSAVE */
        btl     $27, %ecx
        jnc     .Lno_avx2
        xorl    %ecx, %ecx
        xgetbv                          /* XCR0[2:1] must both be 1 */
        andl    $6, %eax
        cmpl    $6, %eax
        jne     .Lno_avx2
        movl    $7, %eax
        xorl    %ecx, %ecx
        cpuid                           /* ebx[5] = AVX2 */
        btl     $5, %ebx
        jnc     .Lno_avx2
        popq    %rdx
        popq    %rcx
        popq    %rbx

/* ------------------------- vector path (AVX2) -------------------------
   rcx = col   r8 = val   r9 = x   r10 = &rowptr[i]   r11 = &y[i]
   per row: rdi = k (index into col/val), rdx = end, rax = scratch
   ymm0 = 4-lane accumulator,  ymm1 = gathered x values,
   ymm2 = column indices,      ymm4 = gather mask, ymm5 = values,
   xmm7 = scalar accumulator for the tail
   -------------------------------------------------------------------- */
        .p2align 4
.Lrow_vec:
        movq    (%r10), %rdi            /* k   = rowptr[i]   */
        movq    8(%r10), %rdx           /* end = rowptr[i+1] */
        addq    $8, %r10
        vpxor   %xmm0, %xmm0, %xmm0     /* 4-lane accumulator = 0   */
        vpxor   %xmm7, %xmm7, %xmm7     /* scalar accumulator = 0   */

        cmpq    %rdx, %rdi              /* empty row? */
        jae     .Lrow_store

        movq    %rdx, %rax
        subq    %rdi, %rax              /* non-zeros in this row */
        cmpq    $4, %rax
        jl      .Lrow_tail              /* 1..3 non-zeros: skip gather */
        leaq    -4(%rdx), %rax          /* rax = end - 4 (block limit) */

        .p2align 4
.Lchunk4:                               /* four non-zeros per iteration */
        vmovdqu (%rcx,%rdi,8), %ymm2    /* col[k .. k+3]                   */
        vpshufd $0x08, %ymm2, %ymm2     /* low dword of every 64-bit index */
        vpermq  $0x08, %ymm2, %ymm2     /* four dword indices, low 128b    */
        vpcmpeqd %ymm4, %ymm4, %ymm4    /* all-ones mask                   */
        vgatherdpd %ymm4, (%r9,%xmm2,8), %ymm1  /* ymm1 = x[col[k..k+3]]   */
        vmovupd (%r8,%rdi,8), %ymm5     /* val[k .. k+3]                   */
        vmulpd  %ymm5, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $4, %rdi
        cmpq    %rax, %rdi
        jbe     .Lchunk4                /* while k <= end - 4 */

.Lrow_tail:                             /* remaining 0..3 non-zeros */
        cmpq    %rdx, %rdi
        jae     .Lrow_store
        movq    (%rcx,%rdi,8), %rax     /* c = col[k]  */
        vmovsd  (%r9,%rax,8), %xmm1     /* x[c]        */
        vmovsd  (%r8,%rdi,8), %xmm2     /* val[k]      */
        vmulsd  %xmm2, %xmm1, %xmm1
        vaddsd  %xmm1, %xmm7, %xmm7     /* acc_tail += val[k]*x[c] */
        incq    %rdi
        jmp     .Lrow_tail

.Lrow_store:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0     /* [l0+l2, l1+l3] */
        vhaddpd %xmm0, %xmm0, %xmm0     /* [sum, sum]     */
        vaddsd  %xmm7, %xmm0, %xmm0     /* add scalar remainder */
        vmovsd  %xmm0, (%r11)           /* y[i] = row sum */
        addq    $8, %r11
        decq    %rsi
        jne     .Lrow_vec
        vzeroupper
        ret

.Lno_avx2:
        popq    %rdx
        popq    %rcx
        popq    %rbx

/* ------------------- scalar path (plain SSE2) ------------------- */
.Lscalar_full:
        .p2align 4
.Lrow_sca:
        movq    (%r10), %rdi            /* k   = rowptr[i]   */
        movq    8(%r10), %rdx           /* end = rowptr[i+1] */
        addq    $8, %r10
        pxor    %xmm0, %xmm0            /* accumulator = 0 */
.Ltail_sca:
        cmpq    %rdx, %rdi
        jae     .Lstore_sca
        movq    (%rcx,%rdi,8), %rax     /* c = col[k]  */
        movsd   (%r9,%rax,8), %xmm1     /* x[c]        */
        movsd   (%r8,%rdi,8), %xmm2     /* val[k]      */
        mulsd   %xmm2, %xmm1
        addsd   %xmm1, %xmm0
        incq    %rdi
        jmp     .Ltail_sca
.Lstore_sca:
        movsd   %xmm0, (%r11)           /* y[i] */
        addq    $8, %r11
        decq    %rsi
        jne     .Lrow_sca
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
