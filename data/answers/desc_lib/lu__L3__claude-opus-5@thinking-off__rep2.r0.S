/* call-id: 063279 */
/* long lu(long n, double *A, long *ipiv) */
/* LU factorisation with partial pivoting, row-major, in place. */

        .text
        .globl  lu
        .type   lu, @function

/* Register plan:
   rdi = n
   rsi = A
   rdx = ipiv
   r8  = k (current column)
   r9  = first singular column + 1 (result), 0 if none
   r10 = n*8 (row stride in bytes)
   r11 = scratch
*/

lu:
        push    %rbp
        mov     %rsp, %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        xor     %r9, %r9                /* result = 0 */
        xor     %r8, %r8                /* k = 0 */
        mov     %rdi, %r10
        shl     $3, %r10                /* row stride in bytes */

.Lcol_loop:
        cmp     %rdi, %r8
        jge     .Ldone

/* ---- find pivot: scan rows k..n-1 of column k ---- */
        /* address of A[k*n + k] */
        mov     %r8, %rax
        imul    %r10, %rax              /* k*n*8 */
        lea     (%rsi,%rax), %r11       /* &A[k*n] */
        lea     (%r11,%r8,8), %r11      /* &A[k*n+k] */

        mov     %r8, %rbx               /* p = k */
        vxorpd  %xmm1, %xmm1, %xmm1     /* best = 0.0 */
        vmovsd  (%r11), %xmm0
        vandpd  .Labsmask(%rip), %xmm0, %xmm1   /* best = |A[k][k]| */

        mov     %r8, %rcx               /* i = k */
        mov     %r11, %r12              /* ptr = &A[k][k] */
.Lpiv_loop:
        inc     %rcx
        cmp     %rdi, %rcx
        jge     .Lpiv_done
        add     %r10, %r12
        vmovsd  (%r12), %xmm0
        vandpd  .Labsmask(%rip), %xmm0, %xmm0
        vcomisd %xmm1, %xmm0            /* |A[i][k]| > best ? */
        jbe     .Lpiv_loop
        vmovapd %xmm0, %xmm1
        mov     %rcx, %rbx
        jmp     .Lpiv_loop
.Lpiv_done:

        /* store ipiv[k] = p */
        mov     %rbx, (%rdx,%r8,8)

        /* if best == 0 -> singular column */
        vxorpd  %xmm2, %xmm2, %xmm2
        vcomisd %xmm2, %xmm1
        jbe     .Lsingular              /* best <= 0 means best == 0 */

/* ---- swap rows k and p (full length) ---- */
        cmp     %r8, %rbx
        je      .Lnoswap

        mov     %r8, %rax
        imul    %r10, %rax
        lea     (%rsi,%rax), %r13       /* &A[k*n] */
        mov     %rbx, %rax
        imul    %r10, %rax
        lea     (%rsi,%rax), %r14       /* &A[p*n] */

        xor     %rcx, %rcx
.Lswap_loop:
        mov     %rdi, %rax
        sub     %rcx, %rax
        cmp     $4, %rax
        jl      .Lswap_tail
        vmovupd (%r13,%rcx,8), %ymm0
        vmovupd (%r14,%rcx,8), %ymm1
        vmovupd %ymm1, (%r13,%rcx,8)
        vmovupd %ymm0, (%r14,%rcx,8)
        add     $4, %rcx
        jmp     .Lswap_loop
.Lswap_tail:
        cmp     %rdi, %rcx
        jge     .Lnoswap
        vmovsd  (%r13,%rcx,8), %xmm0
        vmovsd  (%r14,%rcx,8), %xmm1
        vmovsd  %xmm1, (%r13,%rcx,8)
        vmovsd  %xmm0, (%r14,%rcx,8)
        inc     %rcx
        jmp     .Lswap_tail
.Lnoswap:

/* ---- scale and update ---- */
        /* pivot value at A[k][k] */
        mov     %r8, %rax
        imul    %r10, %rax
        lea     (%rsi,%rax), %r13       /* &A[k*n] : pivot row base */
        vmovsd  (%r13,%r8,8), %xmm3     /* pivot */

        /* r14 = &A[(k+1)*n] : first row below */
        lea     (%r13,%r10), %r14
        mov     %r8, %r15
        inc     %r15                    /* i = k+1 */

        /* number of trailing columns: nc = n - (k+1) */
        mov     %rdi, %r12
        sub     %r15, %r12              /* nc */

.Lrow_loop:
        cmp     %rdi, %r15
        jge     .Lcol_next

        /* l = A[i][k] / pivot */
        vmovsd  (%r14,%r8,8), %xmm0
        vdivsd  %xmm3, %xmm0, %xmm0
        vmovsd  %xmm0, (%r14,%r8,8)

        test    %r12, %r12
        jle     .Lrow_adv

        /* broadcast l */
        vbroadcastsd %xmm0, %ymm4

        /* pointers to column k+1 of row i and row k */
        lea     8(%r14,%r8,8), %rax     /* &A[i][k+1] */
        lea     8(%r13,%r8,8), %rcx     /* &A[k][k+1] */

        xor     %rbx, %rbx              /* j = 0 */
.Lupd4:
        mov     %r12, %r11
        sub     %rbx, %r11
        cmp     $4, %r11
        jl      .Lupd1
        vmovupd (%rax,%rbx,8), %ymm0
        vmovupd (%rcx,%rbx,8), %ymm1
        vfnmadd231pd %ymm4, %ymm1, %ymm0
        vmovupd %ymm0, (%rax,%rbx,8)
        add     $4, %rbx
        jmp     .Lupd4
.Lupd1:
        cmp     %r12, %rbx
        jge     .Lrow_adv
        vmovsd  (%rax,%rbx,8), %xmm0
        vmovsd  (%rcx,%rbx,8), %xmm1
        vmulsd  %xmm4, %xmm1, %xmm1
        vsubsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rax,%rbx,8)
        inc     %rbx
        jmp     .Lupd1

.Lrow_adv:
        add     %r10, %r14
        inc     %r15
        jmp     .Lrow_loop

.Lsingular:
        test    %r9, %r9
        jnz     .Lcol_next
        mov     %r8, %r9
        inc     %r9                     /* result = k+1 */

.Lcol_next:
        inc     %r8
        jmp     .Lcol_loop

.Ldone:
        vzeroupper
        mov     %r9, %rax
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
