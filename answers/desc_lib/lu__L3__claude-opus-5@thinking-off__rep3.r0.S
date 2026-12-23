/* call-id: 723954 */
/* long lu(long n, double *A, long *ipiv)
 *
 * LU factorisation with partial pivoting, row-major, in place.
 *
 *   rdi = n, rsi = A, rdx = ipiv
 *   returns k+1 for the first singular column k, else 0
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

        /* Outer-loop register allocation:
         *   r8  = n
         *   rsi = A
         *   rdx = ipiv
         *   r9  = k
         *   r10 = n*8 (row stride in bytes)
         *   r11 = &A[k*n + k]
         *   rbx = return value
         *   xmm7 = |.| mask
         */
        mov     %rdi, %r8
        xor     %r9, %r9
        xor     %rbx, %rbx
        mov     %rdi, %r10
        shl     $3, %r10
        mov     %rsi, %r11

        mov     $0x7fffffffffffffff, %rax
        movq    %rax, %xmm7
        movddup %xmm7, %xmm7

.Lcol_loop:
        cmp     %r8, %r9
        jge     .Ldone

        /* ---- pivot search: p = argmax_{i>=k} |A[i][k]|, first max wins ---- */
        mov     %r9, %rax               /* p */
        mov     %r11, %rdi              /* &A[i][k] */
        movsd   (%rdi), %xmm0
        andpd   %xmm7, %xmm0            /* best */
        lea     1(%r9), %rcx            /* i */

.Lpiv_loop:
        cmp     %r8, %rcx
        jge     .Lpiv_done
        add     %r10, %rdi
        movsd   (%rdi), %xmm1
        andpd   %xmm7, %xmm1
        comisd  %xmm0, %xmm1
        jbe     .Lpiv_next
        movapd  %xmm1, %xmm0
        mov     %rcx, %rax
.Lpiv_next:
        inc     %rcx
        jmp     .Lpiv_loop

.Lpiv_done:
        mov     %rax, (%rdx,%r9,8)      /* ipiv[k] = p */

        /* zero pivot -> record k+1 (first time only) and skip the column */
        xorpd   %xmm1, %xmm1
        ucomisd %xmm1, %xmm0
        jp      .Lnonzero               /* NaN: treat as non-zero */
        jne     .Lnonzero
        test    %rbx, %rbx
        jnz     .Lnext_col
        lea     1(%r9), %rbx
        jmp     .Lnext_col

.Lnonzero:
        /* ---- swap rows k and p over their full length ---- */
        cmp     %r9, %rax
        je      .Lno_swap

        mov     %r9, %rdi
        imul    %r10, %rdi
        add     %rsi, %rdi              /* &A[k][0] */
        mov     %rax, %rcx
        imul    %r10, %rcx
        add     %rsi, %rcx              /* &A[p][0] */

        mov     %r8, %r12               /* remaining = n */
.Lswap4:
        cmp     $4, %r12
        jl      .Lswap1
        vmovupd (%rdi), %ymm0
        vmovupd (%rcx), %ymm1
        vmovupd %ymm1, (%rdi)
        vmovupd %ymm0, (%rcx)
        add     $32, %rdi
        add     $32, %rcx
        sub     $4, %r12
        jmp     .Lswap4
.Lswap1:
        test    %r12, %r12
        jle     .Lno_swap
        movsd   (%rdi), %xmm0
        movsd   (%rcx), %xmm1
        movsd   %xmm1, (%rdi)
        movsd   %xmm0, (%rcx)
        add     $8, %rdi
        add     $8, %rcx
        dec     %r12
        jmp     .Lswap1

.Lno_swap:
        /* ---- elimination over rows k+1..n-1 ---- */
        mov     %r8, %r14
        sub     %r9, %r14
        dec     %r14                    /* m = n-1-k */
        test    %r14, %r14
        jle     .Lnext_col

        vmovsd  (%r11), %xmm6           /* pivot = A[k][k] */
        mov     %r11, %r15              /* &A[i][k], walks down rows */
        mov     %r14, %rcx              /* rows remaining */

.Lrow_loop:
        add     %r10, %r15
        vmovsd  (%r15), %xmm0
        vdivsd  %xmm6, %xmm0, %xmm0
        vmovsd  %xmm0, (%r15)           /* A[i][k] = multiplier */
        vbroadcastsd %xmm0, %ymm2

        lea     8(%r11), %rdi           /* &A[k][k+1] */
        lea     8(%r15), %r12           /* &A[i][k+1] */
        mov     %r14, %r13              /* count = n-1-k */

.Linner8:
        cmp     $8, %r13
        jl      .Linner4
        vmovupd (%rdi), %ymm0
        vmovupd 32(%rdi), %ymm1
        vmovupd (%r12), %ymm3
        vmovupd 32(%r12), %ymm4
        vfnmadd231pd %ymm2, %ymm0, %ymm3
        vfnmadd231pd %ymm2, %ymm1, %ymm4
        vmovupd %ymm3, (%r12)
        vmovupd %ymm4, 32(%r12)
        add     $64, %rdi
        add     $64, %r12
        sub     $8, %r13
        jmp     .Linner8

.Linner4:
        cmp     $4, %r13
        jl      .Linner1
        vmovupd (%rdi), %ymm0
        vmovupd (%r12), %ymm3
        vfnmadd231pd %ymm2, %ymm0, %ymm3
        vmovupd %ymm3, (%r12)
        add     $32, %rdi
        add     $32, %r12
        sub     $4, %r13
        jmp     .Linner4

.Linner1:
        test    %r13, %r13
        jle     .Lrow_next
        vmovsd  (%rdi), %xmm0
        vmovsd  (%r12), %xmm3
        vfnmadd231sd %xmm2, %xmm0, %xmm3
        vmovsd  %xmm3, (%r12)
        add     $8, %rdi
        add     $8, %r12
        dec     %r13
        jmp     .Linner1

.Lrow_next:
        dec     %rcx
        jnz     .Lrow_loop

.Lnext_col:
        inc     %r9
        lea     8(%r11,%r10), %r11      /* &A[k+1][k+1] */
        jmp     .Lcol_loop

.Ldone:
        vzeroupper
        mov     %rbx, %rax
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   lu, .-lu
        .section .note.GNU-stack,"",@progbits
