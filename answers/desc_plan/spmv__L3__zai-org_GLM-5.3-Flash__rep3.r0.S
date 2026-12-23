/*
 * spmv - CSR sparse matrix-vector multiply: y = A * x
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * GNU assembler, AT&T syntax, x86-64 Linux, System V ABI.
 * AVX2 only (no AVX-512, no FMA3 dependency).
 */

    .text
    .globl spmv
    .type spmv, @function
spmv:
    /* Save two callee-saved registers to hold the col/val base pointers
     * across the whole call (no pushes inside the loops).
     * y (7th arg) sits at 8(%rsp) on entry, i.e. 24(%rsp) after 2 pushes. */
    push    %rbx
    push    %r12

    mov     24(%rsp), %r11          /* r11 = y cursor   */
    mov     %rcx, %r12              /* r12 = col base   */
    mov     %r8,  %rbx              /* rbx = val base   */
    /* rdi = nrows (outer counter), rdx = rowptr cursor, r9 = x base */

.Lrow_loop:
    /* rowStart = rowptr[i], rowEnd = rowptr[i+1]; advance rowptr cursor */
    mov     (%rdx), %r10            /* rowStart */
    mov     8(%rdx), %rax           /* rowEnd   */
    add     $8, %rdx
    lea     (%r12,%r10,8), %rcx     /* rcx = col  + rowStart */
    lea     (%rbx,%r10,8), %r8      /* r8  = val  + rowStart */
    sub     %r10, %rax              /* rax = n = rowEnd - rowStart */

    vpxor   %xmm0, %xmm0, %xmm0     /* accumulator = 0 (empty rows -> 0.0) */

    /* ---- vector main loop: process 4 nonzeros per iteration ---- */
.Lvloop:
    cmp     $4, %rax
    jl      .Ltail

    vmovupd (%r8), %ymm1            /* val[p..p+3] */
    vmovupd (%rcx), %ymm2           /* col[p..p+3] as int64 */

    /* int64 -> dword index pack: pick dword 0 and 2 of each 128-bit half,
     * then interleave low qwords -> xmm6 = [c0.lo c1.lo c2.lo c3.lo] */
    vextracti128 $1, %ymm2, %xmm5
    vmovdqa %xmm2, %xmm4
    vpshufd $0x88, %xmm4, %xmm4     /* [c0.lo c1.lo c0.lo c1.lo] */
    vpshufd $0x88, %xmm5, %xmm5     /* [c2.lo c3.lo c2.lo c3.lo] */
    vpunpcklqdq %xmm5, %xmm4, %xmm6 /* [c0.lo c1.lo | c2.lo c3.lo] */

    /* gather x[col[p..p+3]] via VSIB (dword indices, scale 8) */
    vpcmpeqd %ymm3, %ymm3, %ymm3    /* regenerate all-ones mask (gather
                                       zeroes mask lanes it uses) */
    vgatherdpd %ymm3, (%r9,%xmm6,8), %ymm2   /* mask=ymm3, dest=ymm2 */

    /* acc += val * x_gathered */
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    add     $32, %rcx               /* 4 longs  = 32 bytes */
    add     $32, %r8                /* 4 doubles = 32 bytes */
    sub     $4, %rax
    jmp     .Lvloop

    /* ---- scalar tail loop: 0..3 remaining nonzeros ---- */
.Ltail:
    test    %rax, %rax
    jz      .Lhsum
    mov     (%rcx), %r10            /* column index (full 64 bits) */
    vmovsd  (%r8), %xmm1            /* val */
    vmovsd  (%r9,%r10,8), %xmm2     /* x[col] */
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rcx
    add     $8, %r8
    dec     %rax
    jnz     .Ltail

    /* ---- horizontal sum of accumulator lanes (upper lanes are 0
            when only the scalar tail ran) ---- */
.Lhsum:
    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = [h2, h3]  */
    vaddpd  %xmm1, %xmm0, %xmm0     /* [h0+h2, h1+h3]   */
    vhaddpd %xmm0, %xmm0, %xmm0     /* lane0 = total    */
    vmovsd  %xmm0, (%r11)           /* store y[i], unaligned-safe */
    add     $8, %r11

    dec     %rdi
    jnz     .Lrow_loop

    pop     %r12
    pop     %rbx
    ret
.Lend:
    .size spmv, .Lend - spmv
