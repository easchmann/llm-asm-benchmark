        .text
        .globl  lu
        .type   lu, @function

/* long lu(long n (rdi), double *A (rsi), long *ipiv (rdx))
 *
 * register map inside the k-loop:
 *   r8  = n
 *   r9  = A
 *   r10 = ipiv
 *   r15 = rowb = 8*n
 *   r11 = k
 *   r13 = &A[k*n]
 *   r14 = &A[k*n+k]
 *   rax = result (0, or first singular column + 1)
 *   xmm15 = abs mask
 * scratch: rbx, rcx, rdx, rsi, rdi, rbp, r12
 */
lu:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r8               /* n    */
        mov     %rsi, %r9               /* A    */
        mov     %rdx, %r10              /* ipiv */
        xor     %eax, %eax              /* result = 0 */

        test    %r8, %r8
        jle     .Lret

        vmovapd .Labsmask(%rip), %xmm15
        lea     0(,%r8,8), %r15         /* rowb = n*8 */
        xor     %r11, %r11              /* k = 0 */

/* ------------------------------------------------------------------ */
.Lkloop:
        mov     %r11, %r13
        imul    %r15, %r13
        add     %r9, %r13               /* &A[k*n]   */
        lea     (%r13,%r11,8), %r14     /* &A[k*n+k] */

/* ---- pivot search: rows i = k .. n-1 ---- */
        mov     %r11, %rbx              /* p    = k   */
        vxorpd  %xmm1, %xmm1, %xmm1     /* best = 0.0 */
        mov     %r14, %rcx              /* ptr  = &A[k*n+k] */
        mov     %r11, %rsi              /* i    = k   */
.Lpsearch:
        vmovsd  (%rcx), %xmm0
        vandpd  %xmm15, %xmm0, %xmm0    /* |v| */
        vucomisd %xmm1, %xmm0           /* |v| ? best */
        jbe     .Lpnext                 /* also skips unordered (NaN) */
        vmovapd %xmm0, %xmm1
        mov     %rsi, %rbx
.Lpnext:
        add     %r15, %rcx
        inc     %rsi
        cmp     %r8, %rsi
        jl      .Lpsearch

        mov     %rbx, (%r10,%r11,8)     /* ipiv[k] = p */

        vxorpd  %xmm2, %xmm2, %xmm2
        vucomisd %xmm2, %xmm1           /* best ? 0.0 */
        jbe     .Lsingular              /* best == 0 -> singular column */

/* ---- swap rows k and p over their full length ---- */
        cmp     %r11, %rbx
        je      .Lnoswap
        mov     %rbx, %rcx
        imul    %r15, %rcx
        add     %r9, %rcx               /* &A[p*n] */
        mov     %r13, %rdx              /* &A[k*n] */
        mov     %r8, %rbp               /* count = n */
.Lswap4:
        cmp     $4, %rbp
        jl      .Lswap1
        vmovupd (%rdx), %ymm0
        vmovupd (%rcx), %ymm1
        vmovupd %ymm1, (%rdx)
        vmovupd %ymm0, (%rcx)
        add     $32, %rdx
        add     $32, %rcx
        sub     $4, %rbp
        jmp     .Lswap4
.Lswap1:
        test    %rbp, %rbp
        jz      .Lnoswap
.Lswap1l:
        vmovsd  (%rdx), %xmm0
        vmovsd  (%rcx), %xmm1
        vmovsd  %xmm1, (%rdx)
        vmovsd  %xmm0, (%rcx)
        add     $8, %rdx
        add     $8, %rcx
        dec     %rbp
        jnz     .Lswap1l
.Lnoswap:

/* ---- scale column k below the diagonal ---- */
        vmovsd  (%r14), %xmm3           /* pivot */
        mov     %r11, %rsi
        inc     %rsi                    /* i = k+1 */
        mov     %r14, %rcx
        jmp     .Ldivtest
.Ldivloop:
        add     %r15, %rcx              /* &A[i*n+k] */
        vmovsd  (%rcx), %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%rcx)
        inc     %rsi
.Ldivtest:
        cmp     %r8, %rsi
        jl      .Ldivloop

/* ---- rank-1 update of the trailing submatrix ---- */
        mov     %r11, %rsi
        inc     %rsi                    /* i = k+1 */
        cmp     %r8, %rsi
        jge     .Lknext                 /* no rows below */
        mov     %r8, %rbp
        sub     %rsi, %rbp              /* len = n-k-1 */
        jz      .Lknext                 /* no columns right of k */

        lea     8(%r14), %rdi           /* &A[k*n+k+1]      (source row) */
        lea     (%rdi,%r15), %rcx       /* &A[(k+1)*n+k+1]  (dest row)   */
        mov     %r14, %r12              /* &A[k*n+k]                      */
.Liloop:
        add     %r15, %r12              /* &A[i*n+k] */
        vbroadcastsd (%r12), %ymm0      /* factor */

        mov     %rdi, %rbx              /* src */
        mov     %rcx, %rdx              /* dst */
        mov     %r8, %rbp
        sub     %r11, %rbp
        dec     %rbp                    /* count = n-k-1 */
.Lj4:
        cmp     $4, %rbp
        jl      .Lj1
        vmovupd (%rbx), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%rdx), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rdx)
        add     $32, %rbx
        add     $32, %rdx
        sub     $4, %rbp
        jmp     .Lj4
.Lj1:
        test    %rbp, %rbp
        jz      .Lidone
.Lj1l:
        vmovsd  (%rbx), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%rdx), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdx)
        add     $8, %rbx
        add     $8, %rdx
        dec     %rbp
        jnz     .Lj1l
.Lidone:
        add     %r15, %rcx              /* next destination row */
        inc     %rsi
        cmp     %r8, %rsi
        jl      .Liloop
        jmp     .Lknext

.Lsingular:
        test    %rax, %rax
        jnz     .Lknext
        lea     1(%r11), %rax           /* record k+1 */

.Lknext:
        inc     %r11
        cmp     %r8, %r11
        jl      .Lkloop

.Lret:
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

        .section .note.GNU-stack,"",@progbits
