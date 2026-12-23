/* long lu(long n, double *A, long *ipiv)
 *   rdi = n, rsi = A (row-major n x n), rdx = ipiv
 *   returns rax = 0 on success, or k+1 where k is the first column
 *   whose pivot search maximum was zero.
 *
 * Register use:
 *   rbx = row stride in bytes (n*8)      r8  = k
 *   r9  = return value (first zero col +1, else 0)
 *   r10 = i / temp        r11 = p (pivot row)
 *   r12 = &A[k][0]        r13 = j          r14 = element counter
 *   xmm15 = 0x7fffffffffffffff (absolute-value mask)
 */
    .text
    .globl  lu
    .type   lu, @function
lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdi, %rbx
    shl     $3, %rbx                        /* row stride = n*8 */

    movabs  $0x7fffffffffffffff, %rax
    vmovq   %rax, %xmm15
    vpunpcklqdq %xmm15, %xmm15, %xmm15      /* abs mask in both lanes */

    xor     %r8d, %r8d                      /* k = 0 */
    xor     %r9d, %r9d                      /* result = 0 */

.Lcol_loop:
    cmp     %rdi, %r8
    jae     .Lret

    /* ---- pivot search: p = first argmax_{i>=k} |A[i][k]| ---- */
    mov     %r8, %r11                       /* p = k */
    mov     %r8, %rax
    imul    %rdi, %rax
    add     %r8, %rax                       /* k*n + k */
    lea     (%rsi,%rax,8), %rcx             /* &A[k][k] */
    vmovsd  (%rcx), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0
    vmovapd %xmm0, %xmm1                    /* max = |A[k][k]| */
    lea     1(%r8), %r10                    /* i = k+1 */
    add     %rbx, %rcx                      /* &A[k+1][k] */
.Lpiv_loop:
    cmp     %rdi, %r10
    jae     .Lpiv_done
    vmovsd  (%rcx), %xmm0
    vandpd  %xmm15, %xmm0, %xmm0            /* |A[i][k]| */
    vucomisd %xmm1, %xmm0
    jbe     .Lpiv_next                      /* <= : keep first maximum */
    vmovapd %xmm0, %xmm1
    mov     %r10, %r11                      /* p = i */
.Lpiv_next:
    add     %rbx, %rcx
    add     $1, %r10
    jmp     .Lpiv_loop
.Lpiv_done:
    mov     %r11, (%rdx,%r8,8)              /* ipiv[k] = p */

    vmovq   %xmm1, %rax                     /* max is an abs value: */
    test    %rax, %rax                      /* bits zero <=> max == 0.0 */
    jne     .Ldo_swap
    test    %r9, %r9                        /* singular column: remember */
    jne     .Lnext_col                      /* only the first one */
    lea     1(%r8), %r9
.Lnext_col:
    add     $1, %r8
    jmp     .Lcol_loop

    /* ---- swap rows k and p over their full length ---- */
.Ldo_swap:
    cmp     %r8, %r11
    je      .Leliminate
    mov     %r8, %rax
    imul    %rbx, %rax
    lea     (%rsi,%rax), %rcx               /* &A[k][0] */
    mov     %r11, %rax
    imul    %rbx, %rax
    lea     (%rsi,%rax), %r10               /* &A[p][0] */
    xor     %eax, %eax                      /* j = 0 */
    mov     %rdi, %r14                      /* remaining = n */
.Lswap4:
    cmp     $4, %r14
    jb      .Lswap1
    vmovupd (%rcx,%rax,8), %ymm0
    vmovupd (%r10,%rax,8), %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)
    vmovupd %ymm0, (%r10,%rax,8)
    add     $4, %rax
    sub     $4, %r14
    jmp     .Lswap4
.Lswap1:
    test    %r14, %r14
    jz      .Leliminate
.Lswap1_loop:
    vmovsd  (%rcx,%rax,8), %xmm0
    vmovsd  (%r10,%rax,8), %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)
    vmovsd  %xmm0, (%r10,%rax,8)
    add     $1, %rax
    sub     $1, %r14
    jnz     .Lswap1_loop

    /* ---- divide column below diagonal, rank-1 trailing update ---- */
.Leliminate:
    mov     %r8, %r12
    imul    %rbx, %r12
    add     %rsi, %r12                      /* r12 = &A[k][0] */
    vmovsd  (%r12,%r8,8), %xmm2             /* d = A[k][k] */
    lea     1(%r8), %r10                    /* i = k+1 */
.Lrow_loop:
    cmp     %rdi, %r10
    jae     .Lnext_col
    mov     %r10, %rax
    imul    %rbx, %rax
    lea     (%rsi,%rax), %rcx               /* rcx = &A[i][0] */
    vmovsd  (%rcx,%r8,8), %xmm0
    vdivsd  %xmm2, %xmm0, %xmm0             /* q = A[i][k] / d */
    vmovsd  %xmm0, (%rcx,%r8,8)             /* A[i][k] = q */
    lea     1(%r8), %r13                    /* j = k+1 */
    mov     %rdi, %r14
    sub     %r13, %r14                      /* remaining = n-k-1 */
    cmp     $4, %r14
    jb      .Lupd1
    vbroadcastsd %xmm0, %ymm0               /* q in all 4 lanes */
.Lupd4:                                     /* A[i][j] -= q*A[k][j], 4 wide */
    lea     (,%r13,8), %rax
    vmulpd  (%r12,%rax), %ymm0, %ymm1
    vmovupd (%rcx,%rax), %ymm3
    vsubpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax)
    add     $4, %r13
    sub     $4, %r14
    cmp     $4, %r14
    jae     .Lupd4
.Lupd1:                                     /* scalar remainder */
    test    %r14, %r14
    jz      .Lrow_next
.Lupd1_loop:
    vmovsd  (%r12,%r13,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%rcx,%r13,8), %xmm3
    vsubsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%r13,8)
    add     $1, %r13
    sub     $1, %r14
    jnz     .Lupd1_loop
.Lrow_next:
    add     $1, %r10
    jmp     .Lrow_loop

.Lret:
    mov     %r9, %rax
    vzeroupper
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size   lu, .-lu

    .section .note.GNU-stack,"",@progbits
