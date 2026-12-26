/* atax(m, n, A, x, y, tmp)
 *
 *   tmp[i] = sum_j A[i*n + j] * x[j]        (i = 0 .. m-1)
 *   y[j]   = sum_i A[i*n + j] * tmp[i]      (j = 0 .. n-1)
 *
 * System V AMD64:  rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 *
 * Uses SSE2 / AVX only (no AVX2, no AVX-512).
 */

        .text
        .globl  atax
        .type   atax, @function
atax:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $32, %rsp                 /* scratch for the reduction */

        movl    %edi, %ebx                /* rbx = m                       */
        movl    %esi, %r12d               /* r12 = n                       */
        movq    %rdx, %r13                /* r13 = A                       */
        movq    %rcx, %r14                /* r14 = x                       */
        movq    %r8,  %r15                /* r15 = y                       */
        movq    %r9,  %rdi                /* rdi = tmp (base, kept intact) */

        /* ============================================================
         *  First sweep:  tmp[i] = dot( A row i , x )
         * ============================================================ */
        movq    %r13, %rax                /* current row of A              */
        movq    %rdi, %rsi                /* tmp write pointer             */
        movq    %rbx, %r8                 /* rows left                     */

.Lrow1:
        vxorpd  %ymm8, %ymm8, %ymm8       /* accumulator 0 (4 lanes)       */
        vxorpd  %ymm9, %ymm9, %ymm9       /* accumulator 1 (4 lanes)       */
        movq    %rax, %rdx                /* A cursor                      */
        movq    %r14, %rcx                /* x cursor                      */
        movq    %r12, %r10                /* columns left                  */

.Ldot8:
        cmpq    $8, %r10
        jb      .Ldot4
        vmovups (%rdx),   %ymm0
        vmovups 32(%rdx), %ymm1
        vmovups (%rcx),   %ymm2
        vmovups 32(%rcx), %ymm3
        vmulpd  %ymm2, %ymm0, %ymm0
        vmulpd  %ymm3, %ymm1, %ymm1
        vaddpd  %ymm0, %ymm8, %ymm8
        vaddpd  %ymm1, %ymm9, %ymm9
        addq    $64, %rdx
        addq    $64, %rcx
        subq    $8, %r10
        jmp     .Ldot8

.Ldot4:
        cmpq    $4, %r10
        jb      .Ldots
        vmovups (%rdx), %ymm0
        vmovups (%rcx), %ymm1
        vmulpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm8, %ymm8
        addq    $32, %rdx
        addq    $32, %rcx
        subq    $4, %r10

.Ldots:
        vxorpd  %xmm2, %xmm2, %xmm2       /* scalar tail accumulator       */
.Ldots_loop:
        testq   %r10, %r10
        jz      .Ldot_red
        vmovsd  (%rdx), %xmm0
        vmulsd  (%rcx), %xmm0, %xmm0
        vaddsd  %xmm0, %xmm2, %xmm2
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %r10
        jmp     .Ldots_loop

.Ldot_red:
        vaddpd  %ymm9, %ymm8, %ymm8
        vmovups %ymm8, (%rsp)              /* 4 doubles of the vector sum  */
        vxorpd  %xmm0, %xmm0, %xmm0
        vaddsd  (%rsp),  %xmm0, %xmm0
        vaddsd  8(%rsp), %xmm0, %xmm0
        vaddsd  16(%rsp),%xmm0, %xmm0
        vaddsd  24(%rsp),%xmm0, %xmm0
        vaddsd  %xmm2,  %xmm0, %xmm0       /* + scalar tail                */
        vmovsd  %xmm0, (%rsi)

        leaq    (%rax, %r12, 8), %rax      /* next row of A                */
        addq    $8, %rsi                   /* tmp++                        */
        decq    %r8
        jnz     .Lrow1

        /* ============================================================
         *  Zero y
         * ============================================================ */
        vxorpd  %ymm0, %ymm0, %ymm0
        movq    %r15, %rdx
        movq    %r12, %rcx
.Lzero_v:
        cmpq    $4, %rcx
        jb      .Lzero_s
        vmovups %ymm0, (%rdx)
        addq    $32, %rdx
        subq    $4, %rcx
        jmp     .Lzero_v
.Lzero_s:
        testq   %rcx, %rcx
        jz      .Lzero_done
.Lzero_s_loop:
        vmovsd  %xmm0, (%rdx)
        addq    $8, %rdx
        decq    %rcx
        jnz     .Lzero_s_loop
.Lzero_done:

        /* ============================================================
         *  Second sweep:  y[j] += A[i,j] * tmp[i]
         * ============================================================ */
        movq    %r13, %rax                 /* current row of A             */
        movq    %rdi, %rsi                 /* tmp read pointer             */
        movq    %rbx, %r8                  /* rows left                    */

.Lrow2:
        vmovddup (%rsi), %xmm7             /* xmm7 = [t, t]                */
        vinsertf128 $1, %xmm7, %ymm7, %ymm7 /* ymm7 = [t, t, t, t]         */
        movq    %rax, %rdx
        movq    %r15, %rcx
        movq    %r12, %r10

.Lax4:
        cmpq    $4, %r10
        jb      .Laxs
        vmovups (%rdx), %ymm0
        vmovups (%rcx), %ymm1
        vmulpd  %ymm7, %ymm0, %ymm0
        vaddpd  %ymm0, %ymm1, %ymm1
        vmovups %ymm1, (%rcx)
        addq    $32, %rdx
        addq    $32, %rcx
        subq    $4, %r10
        jmp     .Lax4

.Laxs:
        testq   %r10, %r10
        jz      .Lax_next
.Laxs_loop:
        vmovsd  (%rdx), %xmm0
        vmulsd  %xmm7, %xmm0, %xmm0
        vmovsd  (%rcx), %xmm1
        vaddsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)
        addq    $8, %rdx
        addq    $8, %rcx
        decq    %r10
        jnz     .Laxs_loop

.Lax_next:
        leaq    (%rax, %r12, 8), %rax      /* next row of A                */
        addq    $8, %rsi                   /* tmp++                        */
        decq    %r8
        jnz     .Lrow2

        vzeroupper
        addq    $32, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size atax, .-atax
        .section .note.GNU-stack,"",@progbits
