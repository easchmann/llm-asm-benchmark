/* call-id: 775406
 * long lu(long n, double *A, long *ipiv)
 *
 * LU factorisation with partial pivoting, row-major, in place.
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = A, rdx = ipiv, return value in rax
 */

        .section .rodata
        .align 32
.Labsmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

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

        mov     %rdi, %rbx              /* n            */
        mov     %rsi, %r12              /* A            */
        mov     %rdx, %r13              /* ipiv         */
        xor     %eax, %eax              /* info = 0     */

        test    %rbx, %rbx
        jle     .Ldone

        vmovapd .Labsmask(%rip), %xmm15 /* |x| mask     */

        mov     %rbx, %r14
        shl     $3, %r14                /* stride in bytes = n*8 */

        xor     %r8, %r8                /* k = 0        */
        mov     %r12, %r15              /* &A[k][0]     */

/* ------------------------------------------------------------------ */
.Lkloop:
        /* ---- pivot search over rows k..n-1 of column k ---- */
        lea     (%r15,%r8,8), %r9       /* &A[k][k]                   */
        mov     %r8, %r10               /* p    = k                   */
        mov     %r8, %r11               /* i    = k                   */
        mov     %r9, %rcx               /* ptr  = &A[i][k]            */
        vmovsd  (%r9), %xmm0
        vandpd  %xmm15, %xmm0, %xmm0    /* maxv = |A[k][k]|           */

.Lpivloop:
        inc     %r11
        cmp     %rbx, %r11
        jge     .Lpivdone
        add     %r14, %rcx
        vmovsd  (%rcx), %xmm1
        vandpd  %xmm15, %xmm1, %xmm1
        vucomisd %xmm0, %xmm1           /* |A[i][k]| ? maxv           */
        jbe     .Lpivloop               /* not greater (or unordered) */
        vmovapd %xmm1, %xmm0
        mov     %r11, %r10
        jmp     .Lpivloop

.Lpivdone:
        mov     %r10, (%r13,%r8,8)      /* ipiv[k] = p                */

        /* ---- zero column ? ---- */
        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        jp      .Lnonzero               /* NaN  -> not zero           */
        jne     .Lnonzero
        /* largest entry is zero: record first such column, skip work */
        test    %rax, %rax
        jnz     .Lnextk
        lea     1(%r8), %rax
        jmp     .Lnextk

/* ------------------------------------------------------------------ */
.Lnonzero:
        /* ---- swap rows k and p (full length n) ---- */
        cmp     %r8, %r10
        je      .Lnoswap
        mov     %r10, %rcx
        imul    %r14, %rcx
        add     %r12, %rcx              /* &A[p][0]                   */
        mov     %r15, %rsi              /* &A[k][0]                   */
        xor     %r11, %r11
.Lswaploop:
        vmovsd  (%rsi,%r11,8), %xmm2
        vmovsd  (%rcx,%r11,8), %xmm3
        vmovsd  %xmm3, (%rsi,%r11,8)
        vmovsd  %xmm2, (%rcx,%r11,8)
        inc     %r11
        cmp     %rbx, %r11
        jl      .Lswaploop
.Lnoswap:

        /* ---- scale column k below diagonal and rank-1 update ---- */
        lea     (%r15,%r8,8), %r9       /* &A[k][k] (row may have been swapped) */
        vmovsd  (%r9), %xmm4            /* pivot value                */

        lea     1(%r8), %r11            /* i = k+1                    */
        cmp     %rbx, %r11
        jge     .Lnextk

        mov     %r15, %rcx
        add     %r14, %rcx              /* &A[i][0], i = k+1          */

        mov     %rbx, %rbp
        sub     %r11, %rbp              /* m = n-k-1 columns to update*/

.Liloop:
        lea     (%rcx,%r8,8), %rsi      /* &A[i][k]                   */
        vmovsd  (%rsi), %xmm5
        vdivsd  %xmm4, %xmm5, %xmm5     /* l = A[i][k] / pivot        */
        vmovsd  %xmm5, (%rsi)
        vbroadcastsd %xmm5, %ymm6

        lea     8(%rsi), %rdi           /* &A[i][k+1]                 */
        lea     8(%r9), %r10            /* &A[k][k+1]                 */

        mov     %rbp, %rdx
        shr     $2, %rdx                /* number of 4-wide blocks    */
        jz      .Ljtail_entry
.Ljloop4:
        vmovupd (%r10), %ymm7
        vmovupd (%rdi), %ymm8
        vmulpd  %ymm6, %ymm7, %ymm7
        vsubpd  %ymm7, %ymm8, %ymm8
        vmovupd %ymm8, (%rdi)
        add     $32, %r10
        add     $32, %rdi
        dec     %rdx
        jnz     .Ljloop4

.Ljtail_entry:
        mov     %rbp, %rdx
        and     $3, %rdx
        jz      .Ljdone
.Ljtail1:
        vmovsd  (%r10), %xmm7
        vmovsd  (%rdi), %xmm8
        vmulsd  %xmm5, %xmm7, %xmm7
        vsubsd  %xmm7, %xmm8, %xmm8
        vmovsd  %xmm8, (%rdi)
        add     $8, %r10
        add     $8, %rdi
        dec     %rdx
        jnz     .Ljtail1

.Ljdone:
        add     %r14, %rcx              /* next row                   */
        inc     %r11
        cmp     %rbx, %r11
        jl      .Liloop

/* ------------------------------------------------------------------ */
.Lnextk:
        add     %r14, %r15              /* &A[k+1][0]                 */
        inc     %r8
        cmp     %rbx, %r8
        jl      .Lkloop

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   lu, .-lu
        .section .note.GNU-stack,"",@progbits
