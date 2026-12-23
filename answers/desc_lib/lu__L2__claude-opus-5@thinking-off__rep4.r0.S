    .text
    .globl lu
    .type   lu, @function

/* long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A, rdx = ipiv
 *
 * Right-looking LU with partial pivoting (Doolittle / LAPACK dgetrf
 * unblocked, "getf2" style), row-major.
 */
lu:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp              /* scratch: -8, -16 relative to rbp-48 area */

    mov     %rdi, %r8              /* n */
    mov     %rsi, %r9              /* A */
    mov     %rdx, %r10             /* ipiv */

    movq    $0, -56(%rbp)          /* info = 0 (first singular k+1) */

    lea     0(,%r8,8), %r11        /* row stride in bytes = 8n */

    vmovapd .Labsmask(%rip), %xmm7 /* |x| mask, kept in xmm7 */

    xor     %rbx, %rbx             /* k = 0 */

.Lk_loop:
    cmp     %r8, %rbx
    jge     .Ldone

    /* r12 = &A[k][0], r13 = &A[k][k] */
    mov     %rbx, %rcx
    imul    %r11, %rcx
    lea     (%r9,%rcx), %r12
    lea     (%r12,%rbx,8), %r13

    /* ---------- pivot search: smallest i>=k maximising |A[i][k]| ---------- */
    mov     %rbx, %r14             /* piv = k */
    vmovsd  (%r13), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0    /* best = |A[k][k]| */

    mov     %rbx, %rcx             /* i */
    mov     %r13, %rdi             /* &A[i][k] */
.Lpiv_loop:
    inc     %rcx
    cmp     %r8, %rcx
    jge     .Lpiv_done
    add     %r11, %rdi
    vmovsd  (%rdi), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1
    vcomisd %xmm0, %xmm1           /* strictly greater -> new pivot */
    jbe     .Lpiv_loop
    vmovapd %xmm1, %xmm0
    mov     %rcx, %r14
    jmp     .Lpiv_loop
.Lpiv_done:

    mov     %r14, (%r10,%rbx,8)    /* ipiv[k] = piv */

    /* zero pivot? (best == 0) */
    vxorpd  %xmm1, %xmm1, %xmm1
    vcomisd %xmm1, %xmm0
    jne     .Lnonsingular
    jp      .Lnonsingular
    cmpq    $0, -56(%rbp)
    jne     .Lnext_k
    lea     1(%rbx), %rax
    mov     %rax, -56(%rbp)
    jmp     .Lnext_k

.Lnonsingular:
    /* ---------- interchange rows k and piv (all n columns) ---------- */
    cmp     %rbx, %r14
    je      .Lno_swap
    mov     %r14, %rcx
    imul    %r11, %rcx
    lea     (%r9,%rcx), %r15       /* &A[piv][0] */
    xor     %rcx, %rcx
.Lswap_loop:
    cmp     %r8, %rcx
    jge     .Lno_swap
    vmovsd  (%r12,%rcx,8), %xmm2
    vmovsd  (%r15,%rcx,8), %xmm3
    vmovsd  %xmm3, (%r12,%rcx,8)
    vmovsd  %xmm2, (%r15,%rcx,8)
    inc     %rcx
    jmp     .Lswap_loop
.Lno_swap:

    /* ---------- eliminate: for i>k: l=A[i][k]/A[k][k]; row_i -= l*row_k ---- */
    vmovsd  (%r13), %xmm0          /* pivot value */

    mov     %r8, %r15
    sub     %rbx, %r15
    dec     %r15                   /* m = n-k-1 trailing columns */

    lea     8(%r13), %rax
    mov     %rax, -48(%rbp)        /* pivot-row tail: &A[k][k+1] */

    mov     %rbx, %r14             /* i = k */
    mov     %r13, %rdi             /* &A[i][k] */

.Lrow_loop:
    inc     %r14
    cmp     %r8, %r14
    jge     .Lnext_k
    add     %r11, %rdi

    vmovsd  (%rdi), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1    /* l */
    vmovsd  %xmm1, (%rdi)

    test    %r15, %r15
    jz      .Lrow_loop             /* nothing to the right */

    vbroadcastsd %xmm1, %ymm4
    mov     -48(%rbp), %rsi        /* src = &A[k][k+1] */
    lea     8(%rdi), %rdx          /* dst = &A[i][k+1] */
    mov     %r15, %rcx             /* count */

    sub     $4, %rcx
    jb      .Ltail_prep
.Lvec4:
    vmovupd (%rsi), %ymm5
    vmovupd (%rdx), %ymm6
    vmulpd  %ymm4, %ymm5, %ymm5
    vsubpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    sub     $4, %rcx
    jae     .Lvec4
.Ltail_prep:
    add     $4, %rcx
    jz      .Lrow_loop
.Ltail:
    vmovsd  (%rsi), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  (%rdx), %xmm6
    vsubsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail
    jmp     .Lrow_loop

.Lnext_k:
    inc     %rbx
    jmp     .Lk_loop

.Ldone:
    vzeroupper
    mov     -56(%rbp), %rax
    add     $32, %rsp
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
