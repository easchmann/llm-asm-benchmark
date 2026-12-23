/* LU decomposition with partial pivoting
 * long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv
 * Row-major, A[i*n+j].
 */

        .text
        .globl  lu
        .type   lu, @function

lu:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r8           /* r8  = n                    */
        mov     %rsi, %r9           /* r9  = A base               */
        mov     %rdx, %r10          /* r10 = ipiv                 */
        xor     %eax, %eax          /* eax = info = 0             */

        test    %r8, %r8
        jle     .Ldone

        lea     0(,%r8,8), %r11     /* r11 = row stride in bytes = 8n */

        xor     %r12, %r12          /* r12 = k = 0                */

/* =========================== column loop ========================== */
.Lkloop:
        cmp     %r8, %r12
        jge     .Ldone

        /* rbx = &A[k][k] = A + k*8n + k*8 */
        mov     %r12, %rbx
        imul    %r11, %rbx
        add     %r9, %rbx
        lea     (%rbx,%r12,8), %rbx

        /* ---------------- find pivot row p ---------------- */
        mov     %r12, %r13          /* r13 = p = k              */
        vmovsd  (%rbx), %xmm0
        vandpd  .Labsmask(%rip), %xmm0, %xmm0   /* xmm0 = best = |A[k][k]| */

        mov     %r12, %rcx          /* rcx = i = k              */
        mov     %rbx, %rsi          /* rsi = &A[i][k]           */
.Lpivloop:
        inc     %rcx
        cmp     %r8, %rcx
        jge     .Lpivdone
        add     %r11, %rsi
        vmovsd  (%rsi), %xmm1
        vandpd  .Labsmask(%rip), %xmm1, %xmm1
        /* strictly greater -> keep smallest index on ties */
        vcomisd %xmm0, %xmm1
        jbe     .Lpivloop
        vmovapd %xmm1, %xmm0
        mov     %rcx, %r13
        jmp     .Lpivloop
.Lpivdone:

        mov     %r13, (%r10,%r12,8) /* ipiv[k] = p              */

        /* r14 = &A[p][k] */
        mov     %r13, %r14
        imul    %r11, %r14
        add     %r9, %r14
        lea     (%r14,%r12,8), %r14

        /* if (A[p][k] == 0.0) -> singular branch */
        vmovsd  (%r14), %xmm2
        vxorpd  %xmm3, %xmm3, %xmm3
        vucomisd %xmm3, %xmm2
        jp      .Lnonzero           /* NaN counts as non-zero   */
        jne     .Lnonzero

        /* ---- zero pivot: record info if first occurrence ---- */
        test    %eax, %eax
        jnz     .Lupdate
        lea     1(%r12), %eax       /* info = k+1               */
        jmp     .Lupdate

/* ------------------- swap rows, then scale ------------------- */
.Lnonzero:
        cmp     %r12, %r13
        je      .Lnoswap

        /* row pointers at column 0 */
        mov     %r12, %rsi
        imul    %r11, %rsi
        add     %r9, %rsi           /* rsi = &A[k][0]           */
        mov     %r13, %rdi
        imul    %r11, %rdi
        add     %r9, %rdi           /* rdi = &A[p][0]           */

        xor     %rcx, %rcx          /* j = 0                    */
        mov     %r8, %r15
        and     $-4, %r15           /* n rounded down to mult 4 */
.Lswap4:
        cmp     %r15, %rcx
        jge     .Lswap1
        vmovupd (%rsi,%rcx,8), %ymm0
        vmovupd (%rdi,%rcx,8), %ymm1
        vmovupd %ymm1, (%rsi,%rcx,8)
        vmovupd %ymm0, (%rdi,%rcx,8)
        add     $4, %rcx
        jmp     .Lswap4
.Lswap1:
        cmp     %r8, %rcx
        jge     .Lnoswap
        vmovsd  (%rsi,%rcx,8), %xmm0
        vmovsd  (%rdi,%rcx,8), %xmm1
        vmovsd  %xmm1, (%rsi,%rcx,8)
        vmovsd  %xmm0, (%rdi,%rcx,8)
        inc     %rcx
        jmp     .Lswap1
.Lnoswap:

        /* ---- scale: A[i][k] /= A[k][k] for i = k+1 .. n-1 ---- */
        vmovsd  (%rbx), %xmm4       /* pivot value (after swap)  */
        mov     %r12, %rcx          /* i = k                     */
        mov     %rbx, %rsi          /* &A[i][k]                  */
.Lscale:
        inc     %rcx
        cmp     %r8, %rcx
        jge     .Lupdate
        add     %r11, %rsi
        vmovsd  (%rsi), %xmm5
        vdivsd  %xmm4, %xmm5, %xmm5
        vmovsd  %xmm5, (%rsi)
        jmp     .Lscale

/* ============== trailing submatrix rank-1 update ============== */
/*  for i = k+1..n-1:  for j = k+1..n-1:
 *      A[i][j] -= A[i][k] * A[k][j]
 */
.Lupdate:
        lea     1(%r12), %rcx       /* i = k+1                   */
        cmp     %r8, %rcx
        jge     .Lknext

        /* number of trailing columns m = n-1-k */
        mov     %r8, %r15
        sub     %rcx, %r15          /* r15 = m                   */
        test    %r15, %r15
        jle     .Lknext

        /* rdi = &A[k][k+1] (pivot row, trailing part) */
        lea     8(%rbx), %rdi

        /* rsi = &A[i][k] for i = k+1 */
        lea     (%rbx,%r11), %rsi

        /* r13 = m rounded down to multiple of 4 */
        mov     %r15, %r13
        and     $-4, %r13

.Lirow:
        vbroadcastsd (%rsi), %ymm2  /* ymm2 = A[i][k] (4 copies) */
        /* skip row entirely if multiplier is +0.0 ? no: must
         * preserve exact semantics incl. signed zero / NaN, so
         * always perform the arithmetic. */

        lea     8(%rsi), %r14       /* r14 = &A[i][k+1]          */
        xor     %rdx, %rdx          /* j index within trailing   */

.Lj4:
        cmp     %r13, %rdx
        jge     .Lj1
        vmovupd (%rdi,%rdx,8), %ymm0        /* A[k][k+1+j..]     */
        vmovupd (%r14,%rdx,8), %ymm1        /* A[i][k+1+j..]     */
        vmulpd  %ymm2, %ymm0, %ymm0
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r14,%rdx,8)
        add     $4, %rdx
        jmp     .Lj4

.Lj1:
        cmp     %r15, %rdx
        jge     .Lirownext
        vmovsd  (%rdi,%rdx,8), %xmm0
        vmovsd  (%r14,%rdx,8), %xmm1
        vmulsd  %xmm2, %xmm0, %xmm0
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r14,%rdx,8)
        inc     %rdx
        jmp     .Lj1

.Lirownext:
        add     %r11, %rsi          /* next row                  */
        inc     %rcx
        cmp     %r8, %rcx
        jl      .Lirow

.Lknext:
        inc     %r12
        jmp     .Lkloop

.Ldone:
        vzeroupper
        cltq                        /* sign-extend info to 64    */
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   lu, .-lu

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
