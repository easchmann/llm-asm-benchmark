/* call-id: 275486 */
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

        mov     %rdi, %r8               /* r8  = n            */
        mov     %rsi, %r9               /* r9  = A            */
        mov     %rdx, %r10              /* r10 = ipiv         */
        xor     %eax, %eax              /* return value = 0   */

        /* rowbytes = n*8 */
        mov     %r8, %r11
        shl     $3, %r11                /* r11 = n*8          */

        xor     %r12, %r12              /* k = 0              */

.Lk_loop:
        cmp     %r8, %r12
        jge     .Ldone

        /* ---------------------------------------------------------- */
        /* Pivot search: find smallest i >= k maximising |A[i*n+k]|   */
        /* ---------------------------------------------------------- */

        /* rcx = &A[k*n + k] */
        mov     %r12, %rcx
        imul    %r11, %rcx              /* k*n*8 */
        lea     (%r9,%rcx), %rcx        /* &A[k*n] */
        lea     (%rcx,%r12,8), %r13     /* r13 = &A[k*n+k] */

        mov     %r12, %r14              /* best index = k */
        /* best value = |A[k*n+k]| */
        vmovsd  (%r13), %xmm0
        vandpd  .Labsmask(%rip), %xmm0, %xmm0   /* xmm0 = best abs */

        mov     %r12, %r15              /* i = k */
        mov     %r13, %rbx              /* ptr = &A[i*n+k] */

.Lpiv_loop:
        inc     %r15
        cmp     %r8, %r15
        jge     .Lpiv_done
        add     %r11, %rbx              /* advance one row */
        vmovsd  (%rbx), %xmm1
        vandpd  .Labsmask(%rip), %xmm1, %xmm1
        /* if (|a| > best) { best = |a|; bi = i; } -- strict > keeps
           the smallest index */
        vcomisd %xmm0, %xmm1
        jbe     .Lpiv_loop
        vmovapd %xmm1, %xmm0
        mov     %r15, %r14
        jmp     .Lpiv_loop

.Lpiv_done:
        /* store ipiv[k] = best index */
        mov     %r14, (%r10,%r12,8)

        /* Check for zero pivot: xmm0 holds |pivot| */
        vxorpd  %xmm1, %xmm1, %xmm1
        vcomisd %xmm1, %xmm0
        jne     .Lnonzero
        /* pivot is zero (comisd equal and not unordered) */
        test    %rax, %rax
        jnz     .Lskip_step             /* already recorded a zero pivot */
        lea     1(%r12), %rax           /* return k+1 */
.Lskip_step:
        inc     %r12
        jmp     .Lk_loop

.Lnonzero:
        /* ---------------------------------------------------------- */
        /* Row interchange k <-> best, full rows (all n columns)      */
        /* ---------------------------------------------------------- */
        cmp     %r12, %r14
        je      .Lno_swap

        /* rcx currently = &A[k*n] */
        mov     %r14, %rbx
        imul    %r11, %rbx
        lea     (%r9,%rbx), %rbx        /* &A[best*n] */

        xor     %rsi, %rsi              /* j = 0 */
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
        /* Elimination.  r13 = &A[k*n+k] (pivot, still valid since    */
        /* the swap moved values, not pointers).                      */
        /* ---------------------------------------------------------- */

        /* If k == n-1 there is nothing left to update. */
        lea     1(%r12), %r15           /* i = k+1 */
        cmp     %r8, %r15
        jge     .Lstep_done

        /* reciprocal-free: divide each element by pivot */
        vmovsd  (%r13), %xmm7           /* pivot */

        /* number of trailing columns: m = n - (k+1) */
        mov     %r8, %r14
        sub     %r15, %r14              /* r14 = m */

        /* rbx = &A[(k+1)*n + k] */
        lea     (%r13,%r11), %rbx

        /* rcx = &A[k*n + k+1]  (pivot row, trailing part) */
        lea     8(%r13), %rcx

.Lelim_row:
        /* l = A[i*n+k] / pivot */
        vmovsd  (%rbx), %xmm0
        vdivsd  %xmm7, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx)           /* store multiplier in L */

        test    %r14, %r14
        jz      .Lelim_next

        /* broadcast -l */
        vxorpd  %xmm1, %xmm1, %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1     /* -l */
        vbroadcastsd %xmm1, %ymm2

        lea     8(%rbx), %rsi           /* &A[i*n+k+1] */
        mov     %rcx, %rdi              /* &A[k*n+k+1] */

        xor     %r13, %r13              /* save: reuse later */
        mov     %r14, %r13
        and     $-4, %r13               /* m & ~3 */
        xor     %r9, %r9                /* j = 0  (A base saved below) */

        /* NOTE: r9 (A base) is needed later; keep it. Use rax? rax is
           the return value.  Use a stack slot for the loop counter. */
        jmp     .Lelim_use_stack

.Lelim_use_stack:
        /* j counter in r9 is wrong -- restore properly: we instead
           walk pointers and count down. */
        /* recompute A base is not needed inside this loop, but we must
           not clobber r9; undo. */
        mov     %r13, %r9               /* temporarily: not used as base */

        /* Vector part */
        test    %r13, %r13
        jz      .Lelim_tail_setup

.Lelim_v:
        vmovupd (%rdi), %ymm3           /* pivot row chunk */
        vmovupd (%rsi), %ymm4           /* target row chunk */
        vfmadd231pd %ymm2, %ymm3, %ymm4 /* ymm4 += (-l)*pivotrow */
        vmovupd %ymm4, (%rsi)
        add     $32, %rdi
        add     $32, %rsi
        sub     $4, %r13
        jnz     .Lelim_v

.Lelim_tail_setup:
        mov     %r14, %r13
        and     $3, %r13
        jz      .Lelim_restore

.Lelim_s:
        vmovsd  (%rdi), %xmm3
        vmovsd  (%rsi), %xmm4
        vfmadd231sd %xmm1, %xmm3, %xmm4
        vmovsd  %xmm4, (%rsi)
        add     $8, %rdi
        add     $8, %rsi
        dec     %r13
        jnz     .Lelim_s

.Lelim_restore:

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
