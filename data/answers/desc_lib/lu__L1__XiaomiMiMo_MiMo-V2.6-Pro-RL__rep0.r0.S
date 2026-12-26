/*
 * long lu(long n, double *A, long *ipiv);
 *
 * In-place LU factorization with partial pivoting, A stored row-major
 * (element (i,j) is A[i*n + j]).
 *
 *   info = 0
 *   for k = 0 .. n-1
 *       p = smallest i >= k with |A[i][k]| maximal
 *       ipiv[k] = p
 *       if (A[p][k] != 0) { swap rows k and p; A[i][k] /= A[k][k] (i > k) }
 *       else if (info == 0) info = k + 1
 *       A[i][j] -= A[i][k] * A[k][j]   (i > k, j > k)
 *   return info
 *
 * System V AMD64: n -> %rdi, A -> %rsi, ipiv -> %rdx, result -> %rax
 * Uses AVX 256-bit SIMD only; calls no other function.
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* n    */
        movq    %rsi, %r14              /* A    */
        movq    %rdx, %r13              /* ipiv */
        xorq    %rbx, %rbx              /* info = 0 */
        xorq    %r12, %r12              /* k = 0 */
        movq    %r15, %r11
        shlq    $3, %r11                /* r11 = n*8 = row stride in bytes */
        movabsq $0x7fffffffffffffff, %r10
        vmovq   %r10, %xmm7             /* xmm7 = |x| mask (kept untouched) */

        .p2align 4
.Lk_loop:
        cmpq    %r15, %r12
        jge     .Ldone

        /* r9 = &A[k][0], rsi = &A[k][k] */
        movq    %r12, %rax
        imulq   %r15, %rax              /* k*n */
        leaq    (%r14,%rax,8), %r9
        leaq    (%r9,%r12,8), %rsi

        /* ---------- 1. pivot search: rows k .. n-1 of column k ---------- */
        movq    %rsi, %rdi              /* scanning pointer */
        movq    %r12, %r8               /* p = k */
        vmovsd  (%rdi), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     /* best = |A[k][k]| */
        leaq    1(%r12), %rcx           /* i = k+1 */
        cmpq    %r15, %rcx
        jge     .Lpiv_done

        .p2align 4
.Lpiv_loop:
        addq    %r11, %rdi              /* &A[i][k] */
        vmovsd  (%rdi), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1     /* cand = |A[i][k]| */
        vucomisd %xmm0, %xmm1           /* cand > best ?  */
        jbe     .Lpiv_next              /* <= or unordered: keep old one */
        vmovapd %xmm1, %xmm0            /* best = cand */
        movq    %rcx, %r8               /* p = i */
.Lpiv_next:
        incq    %rcx
        cmpq    %r15, %rcx
        jl      .Lpiv_loop

.Lpiv_done:
        movq    %r8, (%r13,%r12,8)      /* ipiv[k] = p */

        /* ---------- 2. pivot value A[p][k] ---------- */
        movq    %r8, %rax
        imulq   %r15, %rax              /* p*n */
        addq    %r12, %rax              /* p*n + k */
        vmovsd  (%r14,%rax,8), %xmm9    /* pivot */

        vpxor   %xmm2, %xmm2, %xmm2     /* 0.0 */
        vucomisd %xmm2, %xmm9           /* pivot != 0 ? */
        jne     .Lpivot_nonzero
        jp      .Lpivot_nonzero         /* NaN counts as != 0 (C semantics) */

        /* pivot == 0: no swap, no division, record info once */
        testq   %rbx, %rbx
        jne     .Lafter_pivot
        leaq    1(%r12), %rbx           /* info = k + 1 */
        jmp     .Lafter_pivot

.Lpivot_nonzero:
        /* ---------- 3. swap rows k and p (all n columns) ---------- */
        cmpq    %r12, %r8
        je      .Lswap_done
        movq    %r12, %rax
        imulq   %r15, %rax
        leaq    (%r14,%rax,8), %r10     /* &A[k][0] */
        movq    %r8, %rax
        imulq   %r15, %rax
        leaq    (%r14,%rax,8), %rdi     /* &A[p][0] */
        movq    %r15, %rdx              /* elements left */
        .p2align 4
.Lswap_vec:
        cmpq    $4, %rdx
        jl      .Lswap_tail
        vmovupd (%r10), %ymm0
        vmovupd (%rdi), %ymm1
        vmovupd %ymm1, (%r10)
        vmovupd %ymm0, (%rdi)
        addq    $32, %r10
        addq    $32, %rdi
        subq    $4, %rdx
        jmp     .Lswap_vec
.Lswap_tail:
        testq   %rdx, %rdx
        jz      .Lswap_done
        vmovsd  (%r10), %xmm0
        vmovsd  (%rdi), %xmm1
        vmovsd  %xmm1, (%r10)
        vmovsd  %xmm0, (%rdi)
        addq    $8, %r10
        addq    $8, %rdi
        decq    %rdx
        jmp     .Lswap_tail

.Lswap_done:
        /* ---------- 4. A[i][k] /= A[k][k], i = k+1 .. n-1 ---------- */
        movq    %r12, %rax
        imulq   %r15, %rax
        leaq    (%r14,%rax,8), %r9      /* &A[k][0] */
        leaq    (%r9,%r12,8), %rsi      /* &A[k][k] */
        vmovsd  (%rsi), %xmm9           /* pivot after the swap */
        movq    %r15, %rdx
        subq    %r12, %rdx
        decq    %rdx                    /* n - k - 1 */
        jle     .Lafter_pivot
        leaq    1(%r12), %rax
        imulq   %r15, %rax
        leaq    (%r14,%rax,8), %rdi     /* &A[k+1][0] */
        .p2align 4
.Ldiv_loop:
        vmovsd  (%rdi,%r12,8), %xmm1    /* A[i][k] */
        vdivsd  %xmm9, %xmm1, %xmm1     /* /= pivot */
        vmovsd  %xmm1, (%rdi,%r12,8)
        addq    %r11, %rdi
        decq    %rdx
        jg      .Ldiv_loop

        /* ---------- 5. rank-1 update ---------- */
.Lafter_pivot:
        movq    %r15, %rax
        subq    %r12, %rax
        decq    %rax                    /* rows = n - k - 1 */
        jle     .Lk_next

        movq    %r12, %rdx
        imulq   %r15, %rdx
        leaq    (%r14,%rdx,8), %r9      /* &A[k][0]    */
        leaq    1(%r12), %rdx
        imulq   %r15, %rdx
        leaq    (%r14,%rdx,8), %rdi     /* &A[k+1][0]  */
        movq    %rax, %rcx              /* rows left   */
        movq    %r15, %rdx
        subq    %r12, %rdx
        decq    %rdx                    /* columns = n - k - 1 */

        .p2align 4
.Lrow_loop:
        vbroadcastsd (%rdi,%r12,8), %ymm8   /* mult = A[i][k] */
        leaq    1(%r12), %rax
        leaq    (%rdi,%rax,8), %rsi     /* &A[i][k+1] */
        leaq    (%r9,%rax,8), %r8       /* &A[k][k+1] */
        movq    %rdx, %r10              /* columns left */

        cmpq    $12, %r10
        jl      .Lupd_rem
        .p2align 4
.Lupd12:
        vmovupd (%rsi), %ymm0
        vmovupd 32(%rsi), %ymm2
        vmovupd 64(%rsi), %ymm4
        vmovupd (%r8), %ymm1
        vmovupd 32(%r8), %ymm3
        vmovupd 64(%r8), %ymm5
        vmulpd  %ymm8, %ymm1, %ymm1
        vmulpd  %ymm8, %ymm3, %ymm3
        vmulpd  %ymm8, %ymm5, %ymm5
        vsubpd  %ymm1, %ymm0, %ymm0
        vsubpd  %ymm3, %ymm2, %ymm2
        vsubpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm0, (%rsi)
        vmovupd %ymm2, 32(%rsi)
        vmovupd %ymm4, 64(%rsi)
        addq    $96, %rsi
        addq    $96, %r8
        subq    $12, %r10
        cmpq    $12, %r10
        jge     .Lupd12

.Lupd_rem:
        cmpq    $4, %r10
        jl      .Lupd_tail
        .p2align 4
.Lupd4:
        vmovupd (%rsi), %ymm0
        vmovupd (%r8), %ymm1
        vmulpd  %ymm8, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%rsi)
        addq    $32, %rsi
        addq    $32, %r8
        subq    $4, %r10
        cmpq    $4, %r10
        jge     .Lupd4

.Lupd_tail:
        testq   %r10, %r10
        jz      .Lrow_next
        vmovsd  (%rsi), %xmm0
        vmovsd  (%r8), %xmm1
        vmulsd  %xmm8, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rsi)
        addq    $8, %rsi
        addq    $8, %r8
        decq    %r10
        jmp     .Lupd_tail

.Lrow_next:
        addq    %r11, %rdi              /* next row i */
        decq    %rcx
        jg      .Lrow_loop

.Lk_next:
        incq    %r12
        jmp     .Lk_loop

.Ldone:
        vzeroupper
        movq    %rbx, %rax              /* return info */
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size   lu, .-lu

        .section .note.GNU-stack,"",@progbits
