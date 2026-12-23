/*
 * long lu(long n, double *A, long *ipiv);
 *
 * LU factorization with partial pivoting, row-major storage.
 *   A[i*n + j] = A[i][j]
 *
 * On output A holds L (strictly lower triangular, implicit unit diagonal)
 * and U (upper triangular) and ipiv[k] holds the pivot row tested in
 * column k.  Returns 0 if no zero pivot was found, otherwise (k+1) for
 * the first column k whose pivot was zero.
 *
 * System V AMD64:  n -> %rdi, A -> %rsi, ipiv -> %rdx, result -> %rax
 *
 * Register allocation:
 *   %r8   = n                     %rcx  = k (column)
 *   %r9   = A base                %rbp  = &A[k][0]
 *   %r10  = ipiv base             %r15  = p, or &A[i][0] in the update
 *   %r11  = 8*n (row stride)      %r14  = info
 *   %rbx  = &A[k][k+1]            %r12  = &A[i][k+1]
 *   %r13  = m = n-k-1             %rdx,%rdi,%rax = scratch / counters
 *
 * All floating point work uses non-fused multiply + subtract, so every
 * element is computed exactly as  A[i][j] - A[i][k]*A[k][j].
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r8                 /* r8  = n              */
        movq    %rsi, %r9                 /* r9  = A              */
        movq    %rdx, %r10                /* r10 = ipiv           */
        leaq    0(,%r8,8), %r11           /* r11 = 8*n            */
        xorl    %r14d, %r14d              /* info = 0             */
        xorq    %rcx, %rcx                /* k = 0                */
        movq    %r9, %rbp                 /* rbp = &A[0][0]       */

.Lk_loop:
        cmpq    %r8, %rcx
        jge     .Ldone

        /* ---------- 1) pivot search  p = argmax_{i>=k} |A[i][k]| ---------- */
        leaq    (%rbp,%rcx,8), %rdx       /* rdx = &A[i][k], i = k   */
        vmovsd  (%rdx), %xmm0
        vandpd  .Labs(%rip), %xmm0, %xmm0 /* best = |A[k][k]|        */
        movq    %rcx, %r15                /* p = k                   */
        movq    %rcx, %rdi                /* i = k                   */
.Lscan:
        incq    %rdi
        cmpq    %r8, %rdi
        jge     .Lscan_done
        addq    %r11, %rdx                /* -> &A[i][k]             */
        vmovsd  (%rdx), %xmm1
        vandpd  .Labs(%rip), %xmm1, %xmm1
        vucomisd %xmm0, %xmm1             /* if |A[i][k]| > best     */
        jbe     .Lscan                    /* (keeps smallest index)  */
        vmovapd %xmm1, %xmm0
        movq    %rdi, %r15
        jmp     .Lscan
.Lscan_done:
        movq    %r15, (%r10,%rcx,8)       /* ipiv[k] = p             */

        /* ---------- 2) test A[p][k] != 0 ---------- */
        movq    %r15, %rdx
        imulq   %r11, %rdx                /* rdx = p*8n              */
        addq    %r9, %rdx                 /* rdx = &A[p][0]          */
        vmovsd  (%rdx,%rcx,8), %xmm1      /* xmm1 = A[p][k]          */
        vxorpd  %xmm2, %xmm2, %xmm2       /* 0.0                     */
        vucomisd %xmm2, %xmm1
        jp      .Lpivot_ok                /* NaN => A[p][k] != 0     */
        je      .Lpivot_zero              /* == 0 (incl. -0.0)       */

.Lpivot_ok:
        /* ---------- 3) swap rows k and p (all n columns) ---------- */
        cmpq    %r15, %rcx
        je      .Ldiv                     /* p == k, nothing to do   */
        xorq    %r13, %r13                /* idx = 0                 */
        movq    %r8, %r12                 /* remaining = n           */
.Lswap4:
        cmpq    $4, %r12
        jl      .Lswap1
        vmovupd (%rbp,%r13,8), %ymm0
        vmovupd (%rdx,%r13,8), %ymm1
        vmovupd %ymm0, (%rdx,%r13,8)
        vmovupd %ymm1, (%rbp,%r13,8)
        addq    $4, %r13
        subq    $4, %r12
        jmp     .Lswap4
.Lswap1:
        testq   %r12, %r12
        jz      .Ldiv
.Lswap_scal:
        vmovsd  (%rbp,%r13,8), %xmm0
        vmovsd  (%rdx,%r13,8), %xmm1
        vmovsd  %xmm0, (%rdx,%r13,8)
        vmovsd  %xmm1, (%rbp,%r13,8)
        incq    %r13
        decq    %r12
        jnz     .Lswap_scal

        /* ---------- 4) A[i][k] /= A[k][k]  for i = k+1 .. n-1 ---------- */
.Ldiv:
        vmovsd  (%rbp,%rcx,8), %xmm2      /* A[k][k] (after swap)     */
        leaq    (%rbp,%r11), %rdx         /* &A[k+1][0]               */
        movq    %rcx, %rdi
        incq    %rdi
.Ldiv_loop:
        cmpq    %r8, %rdi
        jge     .Lupdate
        vmovsd  (%rdx,%rcx,8), %xmm0
        vdivsd  %xmm2, %xmm0, %xmm0
        vmovsd  %xmm0, (%rdx,%rcx,8)
        addq    %r11, %rdx
        incq    %rdi
        jmp     .Ldiv_loop

        /* zero pivot: record info once, still run the update */
.Lpivot_zero:
        testq   %r14, %r14
        jnz     .Lupdate
        leaq    1(%rcx), %r14             /* info = k+1               */

        /* ---- 5) A[i][j] -= A[i][k]*A[k][j], i>k, j>k -------------- */
.Lupdate:
        movq    %r8, %r13
        subq    %rcx, %r13
        decq    %r13                      /* r13 = m = n-k-1          */
        leaq    8(%rbp,%rcx,8), %rbx      /* rbx = &A[k][k+1]         */
        leaq    (%rbp,%r11), %r15         /* r15 = &A[k+1][0]         */
        movq    %rcx, %rdi
        incq    %rdi                      /* i = k+1                  */
.Lupd_i:
        cmpq    %r8, %rdi
        jge     .Lk_next
        vbroadcastsd (%r15,%rcx,8), %ymm4 /* broadcast A[i][k]        */
        vmovsd  (%r15,%rcx,8), %xmm0      /* A[i][k] scalar copy      */
        leaq    8(%r15,%rcx,8), %r12      /* r12 = &A[i][k+1]         */
        xorq    %rdx, %rdx                /* j index = 0              */
        movq    %r13, %rax
        shrq    $3, %rax                  /* number of 8-wide blocks  */
        testq   %rax, %rax
        jz      .Lupd_tail
.Lupd_vec:
        vmovupd (%rbx,%rdx,8), %ymm1
        vmovupd (%r12,%rdx,8), %ymm2
        vmulpd  %ymm4, %ymm1, %ymm3
        vsubpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r12,%rdx,8)
        vmovupd 32(%rbx,%rdx,8), %ymm1
        vmovupd 32(%r12,%rdx,8), %ymm2
        vmulpd  %ymm4, %ymm1, %ymm3
        vsubpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, 32(%r12,%rdx,8)
        addq    $8, %rdx
        decq    %rax
        jnz     .Lupd_vec
.Lupd_tail:
        movq    %r13, %rax
        subq    %rdx, %rax
        cmpq    $4, %rax
        jl      .Lupd_scal0
        vmovupd (%rbx,%rdx,8), %ymm1
        vmovupd (%r12,%rdx,8), %ymm2
        vmulpd  %ymm4, %ymm1, %ymm3
        vsubpd  %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%r12,%rdx,8)
        addq    $4, %rdx
        jmp     .Lupd_tail
.Lupd_scal0:
        cmpq    %rdx, %r13
        jle     .Lupd_i_next
.Lupd_scal:
        vmovsd  (%rbx,%rdx,8), %xmm1
        vmovsd  (%r12,%rdx,8), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r12,%rdx,8)
        incq    %rdx
        cmpq    %rdx, %r13
        jg      .Lupd_scal
.Lupd_i_next:
        addq    %r11, %r15                /* next row i               */
        incq    %rdi
        jmp     .Lupd_i

.Lk_next:
        addq    $1, %rcx                  /* next column k            */
        addq    %r11, %rbp                /* rbp = &A[k][0]           */
        jmp     .Lk_loop

.Ldone:
        movq    %r14, %rax                /* return info              */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   lu, .-lu

        .section .rodata
        .balign 32
.Labs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
