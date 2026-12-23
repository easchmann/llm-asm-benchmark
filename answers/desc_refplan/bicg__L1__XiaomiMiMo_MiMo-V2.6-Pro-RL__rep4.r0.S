/*
 * bicg(long m, long n, const double *A, double *s, double *q,
 *      const double *p, const double *r)
 *
 *   A : n x m row-major  ->  A(i,j) = A[i*m + j]
 *   s, p : m elements
 *   q, r : n elements
 *
 *   s = 0
 *   for i = 0..n-1:
 *       q[i] = sum_j A(i,j) * p[j]
 *       s[j] += r[i] * A(i,j)      for all j
 *
 * System V AMD64 arguments:
 *   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * Only caller-saved registers are used, no calls are made, so nothing
 * needs to be saved on the stack.
 */

        .text
        .globl  bicg
        .type   bicg, @function
        .align  16
bicg:
        movq    8(%rsp), %r10           /* r10 = r                */
        movq    %rdi, %r11
        andq    $-4, %r11               /* r11 = m & ~3 (4 per iter) */

        /* ============ s[0 .. m-1] = 0 ============ */
        xorl    %eax, %eax              /* j = 0                  */
        vpxor   %ymm0, %ymm0, %ymm0     /* ymm0 = 0.0             */
.Lzero_vec:
        cmpq    %r11, %rax
        jge     .Lzero_scalar
        vmovupd %ymm0, (%rcx,%rax,8)    /* s[j..j+3] = 0          */
        addq    $4, %rax
        jmp     .Lzero_vec

.Lzero_scalar:
        cmpq    %rdi, %rax
        jge     .Lrow_loop
        vmovsd  %xmm0, (%rcx,%rax,8)    /* s[j] = 0 (8 bytes)     */
        incq    %rax
        jmp     .Lzero_scalar

        /* ============ loop over rows of A ============ */
.Lrow_loop:
        vxorpd  %ymm2, %ymm2, %ymm2     /* dot accumulator        */
        vbroadcastsd (%r10), %ymm3      /* ymm3 = r[i] (all lanes) */

        xorl    %eax, %eax              /* j = 0                  */

        /* --- vector part: j = 0, 4, 8, ... < 4*(m/4) --- */
.Lvec_loop:
        cmpq    %r11, %rax
        jge     .Lvec_done
        vmovupd (%rdx,%rax,8), %ymm4    /* a = A(i,j..j+3)        */
        vmovupd (%r9,%rax,8), %ymm5     /* b = p[j..j+3]          */
        vmulpd  %ymm5, %ymm4, %ymm1     /* ymm1 = a * b           */
        vaddpd  %ymm1, %ymm2, %ymm2     /* dot += a * b           */
        vmulpd  %ymm3, %ymm4, %ymm1     /* ymm1 = a * r[i]        */
        vaddpd  (%rcx,%rax,8), %ymm1, %ymm5  /* + s[j..j+3]      */
        vmovupd %ymm5, (%rcx,%rax,8)    /* store s[j..j+3]        */
        addq    $4, %rax
        jmp     .Lvec_loop

.Lvec_done:
        /* reduce the 4 partial dot products into xmm2[0]
         *   ymm2 = [a0 a1 a2 a3]                             */
        vextractf128 $1, %ymm2, %xmm1   /* xmm1 = [a2 a3]         */
        vaddpd  %xmm1, %xmm2, %xmm1     /* xmm1 = [a0+a2 a1+a3]   */
        vunpckhpd %xmm1, %xmm1, %xmm4   /* xmm4 = [a1+a3 a1+a3]   */
        vaddsd  %xmm1, %xmm4, %xmm2     /* xmm2[0] = total        */

        /* --- scalar tail: j = 4*(m/4) .. m-1 --- */
.Lscalar_loop:
        cmpq    %rdi, %rax
        jge     .Lrow_done
        vmovsd  (%rdx,%rax,8), %xmm4    /* a = A(i,j)             */
        vmulsd  (%r9,%rax,8), %xmm4, %xmm5   /* a * p[j]         */
        vaddsd  %xmm5, %xmm2, %xmm2     /* dot += ...             */
        vmulsd  %xmm3, %xmm4, %xmm5     /* a * r[i]               */
        vaddsd  (%rcx,%rax,8), %xmm5, %xmm4  /* + s[j]           */
        vmovsd  %xmm4, (%rcx,%rax,8)    /* store s[j]             */
        incq    %rax
        jmp     .Lscalar_loop

.Lrow_done:
        vmovsd  %xmm2, (%r8)            /* q[i] = row_i . p       */

        leaq    (%rdx,%rdi,8), %rdx     /* next row of A: + 8*m   */
        addq    $8, %r8                 /* next q element         */
        addq    $8, %r10                /* next r element         */
        decq    %rsi
        jnz     .Lrow_loop

        vzeroupper
        ret
        .size   bicg, .-bicg

        .section        .note.GNU-stack,"",@progbits
