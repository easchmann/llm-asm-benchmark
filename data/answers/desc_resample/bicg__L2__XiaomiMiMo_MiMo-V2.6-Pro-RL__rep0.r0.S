/*
 * bicg(long m, long n, const double *A, double *s, double *q,
 *      const double *p, const double *r)
 *
 *   A : n x m matrix, row-major, element (i,j) = A[i*m + j]
 *   p : m elements        r : n elements
 *   s : m elements, overwritten with s = A^T * r
 *   q : n elements, overwritten with q = A * p
 *
 * Single pass over the rows of A:
 *     s[j] += A[i,j] * r[i]        (s is zeroed first)
 *     q[i]  = sum_j A[i,j] * p[j]
 *
 * System V calling convention:
 *   rdi=m  rsi=n  rdx=A  rcx=s  r8=q  r9=p  8(%rsp)=r
 *
 * Only SSE2 / AVX / AVX2 instructions are used.
 */

        .text
        .p2align 4
        .globl  bicg
        .type   bicg, @function

/* ------------------------------------------------------------------
 * CHUNK4 <byte offset>, <ymm accumulator>
 *
 *   loads a 4-element chunk of the current A row:
 *      s[j..j+3] += A * r[i]
 *      acc       += A * p[j..j+3]
 *
 * scratch: ymm13, ymm14   (ymm0 holds the broadcast r[i])
 * ------------------------------------------------------------------ */
        .macro  CHUNK4 off, acc
        vmovupd  \off(%rdx,%r11,1), %ymm13       /* A chunk              */
        vmulpd   %ymm0, %ymm13, %ymm14           /* A * r[i]             */
        vaddpd   \off(%rcx,%r11,1), %ymm14, %ymm14
        vmovupd  %ymm14, \off(%rcx,%r11,1)       /* s[j..] += A * r[i]   */
        vmulpd   \off(%r9,%r11,1), %ymm13, %ymm13/* A * p[j..]           */
        vaddpd   %ymm13, \acc, \acc              /* acc += A * p[j..]    */
        .endm

bicg:
        testq   %rdi, %rdi
        jle     .Lret
        testq   %rsi, %rsi
        jle     .Lret

        movq    8(%rsp), %r10            /* r                             */
        shlq    $3, %rdi                 /* rdi = 8*m = row length in bytes */

        /* --------------------------- s = 0 ---------------------------- */
        vpxor   %ymm1, %ymm1, %ymm1
        xorq    %r11, %r11
        cmpq    $128, %rdi
        jb      .Lzs_small
        movq    %rdi, %rax
        subq    $128, %rax                /* last legal 128-byte start    */
.Lzs_big:
        vmovupd %ymm1, 0x00(%rcx,%r11,1)
        vmovupd %ymm1, 0x20(%rcx,%r11,1)
        vmovupd %ymm1, 0x40(%rcx,%r11,1)
        vmovupd %ymm1, 0x60(%rcx,%r11,1)
        addq    $128, %r11
        cmpq    %rax, %r11
        jbe     .Lzs_big
.Lzs_small:
        cmpq    %rdi, %r11
        jae     .Lzs_done
        vmovsd  %xmm1, (%rcx,%r11,1)      /* leftover 8-byte stores       */
        addq    $8, %r11
        jmp     .Lzs_small
.Lzs_done:

        /* --------------------------- rows ----------------------------- */
.Lrow:
        vbroadcastsd (%r10), %ymm0        /* r[i] -> all 4 lanes          */

        vpxor   %ymm5, %ymm5, %ymm5       /* 4 independent q accumulators */
        vpxor   %ymm6, %ymm6, %ymm6
        vpxor   %ymm7, %ymm7, %ymm7
        vpxor   %ymm8, %ymm8, %ymm8
        vpxor   %xmm10, %xmm10, %xmm10    /* scalar tail accumulator      */

        xorq    %r11, %r11                /* byte offset inside the row   */
        cmpq    $128, %rdi
        jb      .Ltail
        movq    %rdi, %rax
        subq    $128, %rax                /* last legal block offset      */

        .p2align 4
.Lbig:
        CHUNK4  0x00, %ymm5
        CHUNK4  0x20, %ymm6
        CHUNK4  0x40, %ymm7
        CHUNK4  0x60, %ymm8
        addq    $128, %r11
        cmpq    %rax, %r11
        jbe     .Lbig

.Ltail:
        /* remaining elements = (rdi - r11) / 8   (0 .. 15)              */
        movq    %rdi, %rax
        subq    %r11, %rax
        shrq    $3, %rax

        cmpq    $8, %rax
        jb      .Lt4
        CHUNK4  0x00, %ymm5
        CHUNK4  0x20, %ymm6
        addq    $64, %r11
        subq    $8, %rax
.Lt4:
        cmpq    $4, %rax
        jb      .Lscal
        CHUNK4  0x00, %ymm7
        addq    $32, %r11
        subq    $4, %rax

        /* scalar leftovers: at most 3 elements per row                 */
.Lscal:
        testq   %rax, %rax
        jz      .Lfin
.Lscal_loop:
        vmovsd  (%rdx,%r11,1), %xmm13       /* A                          */
        vmulsd  %xmm0, %xmm13, %xmm14       /* A * r[i]                   */
        vaddsd  (%rcx,%r11,1), %xmm14, %xmm14
        vmovsd  %xmm14, (%rcx,%r11,1)       /* s[j] += A * r[i]           */
        vmulsd  (%r9,%r11,1), %xmm13, %xmm13/* A * p[j]                   */
        vaddsd  %xmm10, %xmm13, %xmm10      /* scalar accum               */
        addq    $8, %r11
        decq    %rax
        jnz     .Lscal_loop

        /* ----------- horizontal reduction: q[i] = sum_j ------------- */
.Lfin:
        vaddpd    %ymm6, %ymm5, %ymm5
        vaddpd    %ymm8, %ymm7, %ymm7
        vaddpd    %ymm7, %ymm5, %ymm5
        vextractf128 $1, %ymm5, %xmm13
        vaddpd    %xmm13, %xmm5, %xmm5
        vpermilpd $1, %xmm5, %xmm13
        vaddsd    %xmm13, %xmm5, %xmm5
        vaddsd    %xmm10, %xmm5, %xmm5
        vmovsd    %xmm5, (%r8)              /* q[i]                       */

        /* --------------------------- next row ------------------------ */
        addq    %rdi, %rdx                  /* A   += row length          */
        addq    $8, %r8                     /* q++                        */
        addq    $8, %r10                    /* r++                        */
        decq    %rsi
        jnz     .Lrow

.Lret:
        ret
        .size   bicg, .-bicg

        .section .note.GNU-stack,"",@progbits
