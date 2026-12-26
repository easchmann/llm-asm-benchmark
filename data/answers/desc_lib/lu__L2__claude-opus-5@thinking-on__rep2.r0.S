/* call-id: 070288 */
/* LU factorisation with partial pivoting (right-looking, row-major)
 *
 *   long lu(long n, double *A, long *ipiv)
 *     rdi = n, rsi = A, rdx = ipiv, result in rax
 */

        .text
        .globl  lu
        .type   lu, @function
lu:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        xor     %eax, %eax              /* return value = 0 (no zero pivot yet) */
        test    %rdi, %rdi
        jle     .Ldone

        vmovapd .Labsmask(%rip), %xmm7  /* |x| mask */
        mov     %rdi, %r9
        shl     $3, %r9                 /* r9 = row stride in bytes = 8*n */
        xor     %r8, %r8                /* k = 0 */

/* ------------------------------------------------------------------ */
.Lkloop:
        mov     %r8, %r10
        imul    %r9, %r10
        add     %rsi, %r10              /* r10 = &A[k*n]  (base of row k) */
        lea     (%r10,%r8,8), %r11      /* r11 = &A[k*n+k] */

        /* ---- pivot search: column k, rows k .. n-1 ---------------- */
        mov     %r8, %rbx               /* p = k */
        vmovsd  (%r11), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     /* maxv = |A[k][k]| */
        mov     %r8, %rcx               /* i = k */
        mov     %r11, %r12              /* ptr = &A[i*n+k] */
.Lpiv:
        inc     %rcx
        cmp     %rdi, %rcx
        jge     .Lpivdone
        add     %r9, %r12
        vmovsd  (%r12), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1
        vucomisd %xmm0, %xmm1           /* compare |A[i][k]| with maxv */
        jbe     .Lpiv                   /* keeps first maximum, NaN-safe */
        vmovapd %xmm1, %xmm0
        mov     %rcx, %rbx
        jmp     .Lpiv
.Lpivdone:
        mov     %rbx, (%rdx,%r8,8)      /* ipiv[k] = p */

        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0           /* maxv == 0 ? */
        jp      .Lnonzero               /* NaN -> treat as non-zero pivot */
        jne     .Lnonzero
        /* zero pivot: record first occurrence, no swap, no division */
        test    %rax, %rax
        jnz     .Lnextk
        lea     1(%r8), %rax
        jmp     .Lnextk

/* ------------------------------------------------------------------ */
.Lnonzero:
        /* ---- row interchange k <-> p (full rows) ------------------ */
        cmp     %r8, %rbx
        je      .Lnoswap
        mov     %rbx, %r12
        imul    %r9, %r12
        add     %rsi, %r12              /* r12 = &A[p*n] */
        xor     %rcx, %rcx
.Lswaploop:
        vmovsd  (%r10,%rcx,8), %xmm1
        vmovsd  (%r12,%rcx,8), %xmm2
        vmovsd  %xmm2, (%r10,%rcx,8)
        vmovsd  %xmm1, (%r12,%rcx,8)
        inc     %rcx
        cmp     %rdi, %rcx
        jl      .Lswaploop
.Lnoswap:

        /* ---- elimination ----------------------------------------- */
        vmovsd  (%r10,%r8,8), %xmm3     /* pivot value */
        lea     1(%r8), %r13            /* i = k+1 */
        mov     %r10, %r14
        add     %r9, %r14               /* r14 = &A[i*n] */
.Liloop:
        cmp     %rdi, %r13
        jge     .Lnextk

        vmovsd  (%r14,%r8,8), %xmm4
        vdivsd  %xmm3, %xmm4, %xmm4     /* l = A[i][k] / pivot */
        vmovsd  %xmm4, (%r14,%r8,8)
        vbroadcastsd %xmm4, %ymm5

        lea     1(%r8), %r15            /* j = k+1 */
        lea     (%r14,%r15,8), %rcx     /* dst = &A[i*n+j] */
        lea     (%r10,%r15,8), %r12     /* src = &A[k*n+j] */
        mov     %rdi, %rbp
        sub     %r15, %rbp              /* count = n-k-1 */

        cmp     $8, %rbp
        jl      .Lvec4chk
.Lvec8:
        vmovupd (%r12), %ymm0
        vmovupd 32(%r12), %ymm1
        vmulpd  %ymm5, %ymm0, %ymm0
        vmulpd  %ymm5, %ymm1, %ymm1
        vmovupd (%rcx), %ymm2
        vmovupd 32(%rcx), %ymm3
        vsubpd  %ymm0, %ymm2, %ymm2
        vsubpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm2, (%rcx)
        vmovupd %ymm3, 32(%rcx)
        add     $64, %r12
        add     $64, %rcx
        sub     $8, %rbp
        cmp     $8, %rbp
        jge     .Lvec8
.Lvec4chk:
        cmp     $4, %rbp
        jl      .Ltail
        vmovupd (%r12), %ymm0
        vmulpd  %ymm5, %ymm0, %ymm0
        vmovupd (%rcx), %ymm2
        vsubpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%rcx)
        add     $32, %r12
        add     $32, %rcx
        sub     $4, %rbp
.Ltail:
        test    %rbp, %rbp
        jle     .Linext
.Ltailloop:
        vmovsd  (%r12), %xmm0
        vmulsd  %xmm4, %xmm0, %xmm0
        vmovsd  (%rcx), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rcx)
        add     $8, %r12
        add     $8, %rcx
        dec     %rbp
        jnz     .Ltailloop
.Linext:
        add     %r9, %r14
        inc     %r13
        jmp     .Liloop

/* ------------------------------------------------------------------ */
.Lnextk:
        inc     %r8
        cmp     %rdi, %r8
        jl      .Lkloop

        vzeroupper
.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   lu, .-lu

        .section .rodata
        .align  16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
