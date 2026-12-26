/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 *   A : n x m row-major, A[i*m + j]
 *   s : m   doubles (output)   s[j] = sum_i r[i] * A[i][j]
 *   q : n   doubles (output)   q[i] = sum_j A[i][j] * p[j]
 *
 * System V AMD64 args: rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  (sp+8)=r
 * Only SSE2 / AVX(1) / AVX2 class instructions are used (no FMA, no AVX-512).
 */
        .text
        .globl  bicg
        .type   bicg, @function
        .p2align 4
bicg:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        /* stash arguments */
        mov     %rdx, %r13          /* A current row base (advances/row)  */
        mov     %rcx, %rbx          /* s base (constant)                  */
        mov     %r8,  %r12          /* q cursor (advances 8 bytes/row)    */
        mov     %r9,  %r15          /* p base (constant)                  */
        mov     16(%rbp), %r14      /* r cursor (advances 8 bytes/row)    */

        mov     %rdi, %r9           /* r9 = whole row size in bytes = m*8 */
        shl     $3, %r9
        mov     %rdi, %r8           /* r8 = SIMD part in bytes (m & ~7)*8 */
        and     $-8, %r8
        shl     $3, %r8

        /* ---------------------- s[0..m) = 0.0 ---------------------- */
        vpxor   %ymm15, %ymm15, %ymm15
        mov     %rbx, %rcx
        mov     %rdi, %rax
        shr     $3, %rax
        test    %rax, %rax
        jz      .Lzero_tail
.Lzero_vec:
        vmovupd %ymm15, (%rcx)
        vmovupd %ymm15, 32(%rcx)
        add     $64, %rcx
        dec     %rax
        jnz     .Lzero_vec
.Lzero_tail:
        mov     %rdi, %rax
        and     $7, %rax
        test    %rax, %rax
        jz      .Lzero_done
.Lzero_sc:
        vmovsd  %xmm15, (%rcx)
        add     $8, %rcx
        dec     %rax
        jnz     .Lzero_sc
.Lzero_done:

        /* ------------------------ main loops ----------------------- */
        test    %rsi, %rsi
        jz      .Ldone
        .p2align 4
.Lrow:
        vpxor   %ymm1, %ymm1, %ymm1     /* vector accumulator for q[i]   */
        vpxor   %ymm11, %ymm11, %ymm11  /* 2nd q accumulator (low chunk) */
        vpxor   %xmm0, %xmm0, %xmm0     /* scalar accumulator for tail   */
        vbroadcastsd (%r14), %ymm2       /* ymm2/xmm2 = r[i]              */
        add     $8, %r14
        xor     %r10, %r10              /* byte offset within the row    */

        test    %r8, %r8
        jz      .Ltail
        .p2align 4
.Lvec:                                   /* 8 doubles per iteration      */
        vmovupd   (%r13,%r10), %ymm3      /* A[j   .. j+3]                */
        vmovupd 32(%r13,%r10), %ymm4      /* A[j+4 .. j+7]                */
        vmovupd   (%r15,%r10), %ymm5      /* p[j   .. j+3]                */
        vmovupd 32(%r15,%r10), %ymm6      /* p[j+4 .. j+7]                */

        vmulpd  %ymm3, %ymm5, %ymm7       /* A*p (chunk 1)                */
        vaddpd  %ymm7, %ymm1, %ymm1       /* qacc1 += A*p                 */
        vmulpd  %ymm4, %ymm6, %ymm7       /* A*p (chunk 2)                */
        vaddpd  %ymm7, %ymm11, %ymm11     /* qacc2 += A*p                 */

        vmulpd  %ymm3, %ymm2, %ymm7       /* r[i] * A (chunk 1)           */
        vmulpd  %ymm4, %ymm2, %ymm8       /* r[i] * A (chunk 2)           */
        vmovupd   (%rbx,%r10), %ymm9      /* s[j   .. j+3]                */
        vmovupd 32(%rbx,%r10), %ymm10     /* s[j+4 .. j+7]                */
        vaddpd  %ymm7, %ymm9, %ymm9       /* s += r[i]*A                  */
        vaddpd  %ymm8, %ymm10, %ymm10
        vmovupd %ymm9,   (%rbx,%r10)
        vmovupd %ymm10, 32(%rbx,%r10)

        add     $64, %r10
        cmp     %r10, %r8
        jne     .Lvec
.Ltail:                                  /* scalar remainder of the row  */
        cmp     %r10, %r9
        je      .Lhsum
        .p2align 4
.Ltlop:
        vmovsd  (%r13,%r10), %xmm3        /* A[i][j]                      */
        vmovsd  (%r15,%r10), %xmm5        /* p[j]                         */
        vmulsd  %xmm5, %xmm3, %xmm7       /* A*p                          */
        vaddsd  %xmm7, %xmm0, %xmm0       /* qacc += A*p                  */
        vmulsd  %xmm2, %xmm3, %xmm7       /* r[i]*A                       */
        vmovsd  (%rbx,%r10), %xmm8        /* s[j]                         */
        vaddsd  %xmm7, %xmm8, %xmm8       /* s[j] += r[i]*A               */
        vmovsd  %xmm8, (%rbx,%r10)
        add     $8, %r10
        cmp     %r10, %r9
        jne     .Ltlop
.Lhsum:
        /* q[i] = horizontal sum of both accumulators + scalar tail sum */
        vaddpd  %ymm11, %ymm1, %ymm1
        vextractf128 $1, %ymm1, %xmm3
        vaddpd  %xmm3, %xmm1, %xmm3       /* (s0+s2, s1+s3)               */
        vpermilpd $1, %xmm3, %xmm4
        vaddsd  %xmm4, %xmm3, %xmm3       /* full vector sum              */
        vaddsd  %xmm0, %xmm3, %xmm3       /* add scalar tail sum          */
        vmovsd  %xmm3, (%r12)             /* store q[i]                   */
        add     $8, %r12
        add     %r9, %r13                 /* advance A to next row        */
        dec     %rsi
        jnz     .Lrow
.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
