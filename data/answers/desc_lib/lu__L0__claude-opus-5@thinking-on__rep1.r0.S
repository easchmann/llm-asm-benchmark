/* LU decomposition with partial pivoting (row-major, Crout/right-looking)
 *
 *   long lu(long n, double *A, long *ipiv)
 *
 * SysV: rdi = n, rsi = A, rdx = ipiv, return in rax
 *
 * Register allocation inside the k-loop:
 *   rdi = n
 *   rsi = A (base)
 *   rdx = ipiv
 *   rcx = row stride in bytes (n*8)
 *   r8  = k
 *   r9  = m = n-k-1
 *   r10 = &A[k*n+k]          (advances by stride+8 each k)
 *   r11 = p / scratch
 *   r12 = &A[k*n+k+1]
 *   r13 = scratch / counters
 *   r14 = &A[i*n+k]
 *   r15 = scratch pointer
 *   rax = scratch / counters
 *   rbx = scratch
 *   rbp = info
 *   xmm7 = absolute-value mask
 */

        .text
        .globl  lu
        .type   lu, @function
        .p2align 4
lu:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        xor     %ebp, %ebp              /* info = 0 */
        mov     %rdi, %rcx
        shl     $3, %rcx                /* stride = n*8 bytes */
        xor     %r8d, %r8d              /* k = 0 */
        mov     %rsi, %r10              /* &A[0*n+0] */
        vmovapd .Labsmask(%rip), %xmm7
        vxorpd  %xmm3, %xmm3, %xmm3     /* 0.0 */

        .p2align 4
.Lk_loop:
        cmp     %rdi, %r8
        jge     .Ldone

        mov     %rdi, %r9
        sub     %r8, %r9
        dec     %r9                     /* m = n-k-1 */

/* ---------------- find pivot row p in column k ---------------- */
        mov     %r8, %r11               /* p = k */
        mov     %r10, %rax              /* &A[k*n+k] */
        vmovsd  (%rax), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     /* best = |A[k][k]| */
        test    %r9, %r9
        jle     .Lpiv_done
        mov     %r8, %rbx               /* i = k */
        mov     %r9, %r13               /* count = m */
        .p2align 4
.Lpiv_loop:
        inc     %rbx
        add     %rcx, %rax
        vmovsd  (%rax), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1
        vcomisd %xmm0, %xmm1            /* |A[i][k]| ? best */
        jbe     .Lpiv_next              /* not greater (also unordered) */
        vmovapd %xmm1, %xmm0
        mov     %rbx, %r11              /* p = i */
.Lpiv_next:
        dec     %r13
        jnz     .Lpiv_loop
.Lpiv_done:
        mov     %r11, (%rdx,%r8,8)      /* ipiv[k] = p */

/* ---------------- test pivot value for zero ---------------- */
        mov     %r11, %rax
        sub     %r8, %rax
        imul    %rcx, %rax
        add     %r10, %rax              /* &A[p*n+k] */
        vmovsd  (%rax), %xmm2
        vucomisd %xmm3, %xmm2
        jp      .Lnonzero               /* NaN  -> ( != 0.0 ) is true */
        je      .Lzero

.Lnonzero:
/* ---------------- swap rows k and p (full length n) ---------------- */
        cmp     %r8, %r11
        je      .Lnoswap
        mov     %r8, %rbx
        shl     $3, %rbx                /* k*8 */
        mov     %r10, %r13
        sub     %rbx, %r13              /* &A[k*n+0] */
        mov     %rax, %r14
        sub     %rbx, %r14              /* &A[p*n+0] */
        mov     %rdi, %r15              /* count = n */
        .p2align 4
.Lswap_loop:
        vmovsd  (%r13), %xmm4
        vmovsd  (%r14), %xmm5
        vmovsd  %xmm5, (%r13)
        vmovsd  %xmm4, (%r14)
        add     $8, %r13
        add     $8, %r14
        dec     %r15
        jnz     .Lswap_loop
.Lnoswap:
/* ---------------- scale column below diagonal ---------------- */
        test    %r9, %r9
        jle     .Lupdate
        mov     %r10, %r14
        mov     %r9, %r15
        .p2align 4
.Ldiv_loop:
        add     %rcx, %r14
        vmovsd  (%r14), %xmm4
        vdivsd  %xmm2, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14)
        dec     %r15
        jnz     .Ldiv_loop
        jmp     .Lupdate

.Lzero:
        test    %rbp, %rbp
        jnz     .Lupdate
        lea     1(%r8), %rbp            /* info = k+1 */

/* ---------------- rank-1 update of trailing submatrix ---------------- */
.Lupdate:
        test    %r9, %r9
        jle     .Lk_next

        lea     8(%r10), %r12           /* &A[k*n+k+1] */
        mov     %r10, %r14              /* &A[i*n+k], i = k */
        mov     %r9, %rax               /* row counter = m */

        .p2align 4
.Lupd_i:
        add     %rcx, %r14              /* &A[i*n+k] */
        vbroadcastsd (%r14), %ymm0      /* l = A[i][k] */
        lea     8(%r14), %r15           /* &A[i*n+k+1] */
        mov     %r12, %rbx              /* &A[k*n+k+1] */
        mov     %r9, %r13               /* j count = m */

        sub     $8, %r13
        jb      .Lupd_lt8
        .p2align 4
.Lupd_j8:
        vmovupd (%rbx), %ymm1
        vmovupd 32(%rbx), %ymm3
        vmulpd  %ymm0, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm3, %ymm3
        vmovupd (%r15), %ymm2
        vmovupd 32(%r15), %ymm4
        vsubpd  %ymm1, %ymm2, %ymm2
        vsubpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm2, (%r15)
        vmovupd %ymm4, 32(%r15)
        add     $64, %rbx
        add     $64, %r15
        sub     $8, %r13
        jae     .Lupd_j8
.Lupd_lt8:
        add     $8, %r13                /* r13 = remainder (0..7) */
        sub     $4, %r13
        jb      .Lupd_add4
        vmovupd (%rbx), %ymm1
        vmovupd (%r15), %ymm2
        vmulpd  %ymm0, %ymm1, %ymm1
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r15)
        add     $32, %rbx
        add     $32, %r15
        jmp     .Lupd_scalar
.Lupd_add4:
        add     $4, %r13
.Lupd_scalar:
        test    %r13, %r13
        jz      .Lupd_i_next
        .p2align 4
.Lupd_j1:
        vmovsd  (%rbx), %xmm1
        vmovsd  (%r15), %xmm2
        vmulsd  %xmm0, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r15)
        add     $8, %rbx
        add     $8, %r15
        dec     %r13
        jnz     .Lupd_j1
.Lupd_i_next:
        dec     %rax
        jnz     .Lupd_i

        vxorpd  %xmm3, %xmm3, %xmm3     /* restore 0.0 constant */

.Lk_next:
        inc     %r8
        lea     8(%r10,%rcx,1), %r10    /* &A[k*n+k] for next k */
        jmp     .Lk_loop

.Ldone:
        mov     %rbp, %rax
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   lu, .-lu

        .section .rodata
        .p2align 4
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .section .note.GNU-stack,"",@progbits
