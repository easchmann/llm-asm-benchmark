/* call-id: 139247 */
/* long lu(long n, double *A, long *ipiv)
 *
 * LU factorisation with partial pivoting, row-major.
 *
 * Arguments:
 *   rdi = n
 *   rsi = A
 *   rdx = ipiv
 * Returns:
 *   rax = 0 on success, or k+1 for the first zero pivot column k.
 *
 * Register allocation (stable across the whole routine):
 *   r8  = n
 *   r9  = A base
 *   r10 = ipiv base
 *   r11 = rowbytes = n*8
 *   r12 = k
 *   rax = return value
 * Scratch: rbx, rcx, rsi, rdi, r13, r14, r15 and 4 stack slots at
 *   0(%rsp) .. 24(%rsp)  (allocated BELOW the pushed callee-saved regs).
 */

        .text
        .globl  lu
        .type   lu, @function

lu:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $40, %rsp               /* 4 local slots + pad, keeps 16B align */

        /* local slots:
         *   0(%rsp)  = &A[k*n]
         *   8(%rsp)  = &A[k*n+k]
         *  16(%rsp)  = m = n-(k+1)
         *  24(%rsp)  = &A[k*n+k+1]
         */

        mov     %rdi, %r8               /* n    */
        mov     %rsi, %r9               /* A    */
        mov     %rdx, %r10              /* ipiv */
        xor     %eax, %eax              /* return value = 0 */

        mov     %r8, %r11
        shl     $3, %r11                /* rowbytes = n*8 */

        xor     %r12d, %r12d            /* k = 0 */

.Lk_loop:
        cmp     %r8, %r12
        jge     .Ldone

        /* ---------------------------------------------------------- */
        /* rcx = &A[k*n], r13 = &A[k*n + k]                           */
        /* ---------------------------------------------------------- */
        mov     %r12, %rcx
        imul    %r11, %rcx
        add     %r9, %rcx               /* &A[k*n] */
        lea     (%rcx,%r12,8), %r13     /* &A[k*n+k] */

        mov     %rcx, 0(%rsp)
        mov     %r13, 8(%rsp)

        /* ---------------------------------------------------------- */
        /* Pivot search: smallest i >= k maximising |A[i*n+k]|        */
        /* ---------------------------------------------------------- */
        vmovsd  .Labsmask(%rip), %xmm6  /* abs mask (low lane) */

        mov     %r12, %r14              /* best index = k */
        vmovsd  (%r13), %xmm0
        vandpd  %xmm6, %xmm0, %xmm0     /* best abs */

        mov     %r12, %r15              /* i = k */
        mov     %r13, %rbx              /* ptr = &A[i*n+k] */

.Lpiv_loop:
        inc     %r15
        cmp     %r8, %r15
        jge     .Lpiv_done
        add     %r11, %rbx
        vmovsd  (%rbx), %xmm1
        vandpd  %xmm6, %xmm1, %xmm1
        vcomisd %xmm0, %xmm1            /* strict > keeps smallest index */
        jbe     .Lpiv_loop
        vmovapd %xmm1, %xmm0
        mov     %r15, %r14
        jmp     .Lpiv_loop

.Lpiv_done:
        mov     %r14, (%r10,%r12,8)     /* ipiv[k] = best */

        /* zero pivot?  xmm0 = |pivot| */
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        jp      .Lnonzero               /* NaN -> treat as nonzero */
        jne     .Lnonzero
        test    %rax, %rax
        jnz     .Lskip_step
        lea     1(%r12), %rax
.Lskip_step:
        inc     %r12
        jmp     .Lk_loop

.Lnonzero:
        /* ---------------------------------------------------------- */
        /* Row interchange k <-> best over all n columns              */
        /* ---------------------------------------------------------- */
        cmp     %r12, %r14
        je      .Lno_swap

        mov     0(%rsp), %rcx           /* &A[k*n] */
        mov     %r14, %rbx
        imul    %r11, %rbx
        add     %r9, %rbx               /* &A[best*n] */

        xor     %esi, %esi              /* j = 0 */
        mov     %r8, %rdi
        and     $-4, %rdi               /* n & ~3 */
        test    %rdi, %rdi
        jz      .Lswap_tail

.Lswap_v:
        vmovupd (%rcx,%rsi,8), %ymm0
        vmovupd (%rbx,%rsi,8), %ymm1
        vmovupd %ymm1, (%rcx,%rsi,8)
        vmovupd %ymm0, (%rbx,%rsi,8)
        add     $4, %rsi
        cmp     %rdi, %rsi
        jl      .Lswap_v

.Lswap_tail:
        cmp     %r8, %rsi
        jge     .Lno_swap
.Lswap_s:
        vmovsd  (%rcx,%rsi,8), %xmm0
        vmovsd  (%rbx,%rsi,8), %xmm1
        vmovsd  %xmm1, (%rcx,%rsi,8)
        vmovsd  %xmm0, (%rbx,%rsi,8)
        inc     %rsi
        cmp     %r8, %rsi
        jl      .Lswap_s

.Lno_swap:
        /* ---------------------------------------------------------- */
        /* Elimination over rows i = k+1 .. n-1                       */
        /* ---------------------------------------------------------- */
        mov     8(%rsp), %r13           /* &A[k*n+k] (pivot element) */

        lea     1(%r12), %r15           /* i = k+1 */
        cmp     %r8, %r15
        jge     .Lstep_done

        vmovsd  (%r13), %xmm7           /* pivot value */

        mov     %r8, %r14
        sub     %r15, %r14              /* m = n - (k+1) trailing cols */
        mov     %r14, 16(%rsp)          /* save m */

        lea     8(%r13), %rcx
        mov     %rcx, 24(%rsp)          /* &A[k*n + k+1] : pivot row tail */

        lea     (%r13,%r11), %rbx       /* &A[(k+1)*n + k] */

.Lelim_row:
        /* l = A[i*n+k] / pivot */
        vmovsd  (%rbx), %xmm0
        vdivsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx)

        mov     16(%rsp), %r14          /* m */
        test    %r14, %r14
        jz      .Lelim_next

        /* xmm1 = -l ; ymm2 = broadcast(-l) */
        vxorpd  %xmm1, %xmm1, %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vbroadcastsd %xmm1, %ymm2

        lea     8(%rbx), %rsi           /* &A[i*n+k+1]  (target row) */
        mov     24(%rsp), %rdi          /* &A[k*n+k+1]  (pivot row) */

        mov     %r14, %rcx
        and     $-4, %rcx               /* vector count (multiple of 4) */
        jz      .Lelim_tail

.Lelim_v:
        vmovupd (%rdi), %ymm3
        vmovupd (%rsi), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm5
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%rsi)
        add     $32, %rdi
        add     $32, %rsi
        sub     $4, %rcx
        jnz     .Lelim_v

.Lelim_tail:
        mov     %r14, %rcx
        and     $3, %rcx
        jz      .Lelim_next

.Lelim_s:
        vmovsd  (%rdi), %xmm3
        vmovsd  (%rsi), %xmm4
        vmulsd  %xmm1, %xmm3, %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmovsd  %xmm4, (%rsi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %rcx
        jnz     .Lelim_s

.Lelim_next:
        add     %r11, %rbx              /* next row */
        inc     %r15
        cmp     %r8, %r15
        jl      .Lelim_row

.Lstep_done:
        inc     %r12
        jmp     .Lk_loop

.Ldone:
        vzeroupper
        add     $40, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   lu, .-lu

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
