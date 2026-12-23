    .text
    .globl cholesky
    .type cholesky, @function

/* 
   long cholesky(long n, double *A)
   System V calling convention:
   rdi = n, rsi = A
   Returns: 0 on success, k+1 on failure at step k
*/

cholesky:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp              /* align stack */

    mov     %rdi, %rbx            /* rbx = n */
    mov     %rsi, %r12            /* r12 = A */
    xor     %r13, %r13            /* r13 = k (current row index) */

    test    %rbx, %rbx
    jle     .return_success        /* n <= 0 --> return 0 (though spec says n>=1) */

    /* Main loop over columns k = 0 .. n-1 */
.Louter:
    cmp     %rbx, %r13
    jge     .return_success

    /* Compute L[k][k] = sqrt(A[k][k] - sum_{t<k} L[k][t]^2) */
    vxorpd  %ymm0, %ymm0, %ymm0   /* ymm0 = 0 */
    vmovsd  (%r12), %xmm1         /* xmm1 = A[0][0] (for k=0, else use diag) */
    /* For k>0, we need the diagonal element A[k][k] */
    test    %r13, %r13
    jz      .diag_ready
    mov     %r13, %rax
    imul    %rbx, %rax            /* rax = k * n */
    add     %r13, %rax            /* rax = k*n + k */
    shl     $3, %rax              /* 8*(k*n+k) */
    add     %r12, %rax
    vmovsd  (%rax), %xmm1         /* xmm1 = A[k][k] */

.diag_ready:
    /* Compute sum_{t<k} L[k][t]^2 */
    test    %r13, %r13
    jz      .no_sum               /* k == 0, sum = 0 */

    /* Vectorized dot product of row k (columns 0..k-1) with itself */
    mov     %r13, %rcx            /* rcx = number of elements to sum */
    mov     %r13, %rdx
    imul    %rbx, %rdx            /* rdx = k*n */
    shl     $3, %rdx              /* 8*k*n */
    add     %r12, %rdx            /* rdx = &A[k][0] */
    xor     %eax, %eax            /* loop index offset */
    vxorpd  %ymm2, %ymm2, %ymm2   /* accumulator = 0 */

.Lsum_loop:
    cmp     $4, %rcx
    jl      .sum_tail
    vmovupd (%rdx,%rax,8), %ymm3  /* load 4 doubles */
    vmulpd  %ymm3, %ymm3, %ymm3   /* square */
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4, %rax
    sub     $4, %rcx
    jmp     .Lsum_loop

.sum_tail:
    /* Horizontal add ymm2 -> 2 doubles -> scalar */
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $1, %ymm2, %ymm2, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm4
    vmovsd  %xmm4, %xmm5          /* xmm5 = sum so far (low 64 bits) */

    /* Add tail elements (rcx is 0..3) */
    test    %rcx, %rcx
    jz      .sum_done
.tail_loop:
    vmovsd  (%rdx,%rax,8), %xmm6
    vmulsd  %xmm6, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    inc     %rax
    dec     %rcx
    jnz     .tail_loop
    jmp     .sum_done

.no_sum:
    vxorpd  %xmm5, %xmm5, %xmm5

.sum_done:
    /* xmm1 = A[k][k], xmm5 = sum */
    vsubsd  %xmm5, %xmm1, %xmm1   /* xmm1 = diag - sum */
    vucomisd %xmm1, %xmm0         /* compare 0 with (diag-sum) */
    ja      .not_positive_definite /* if 0 > diag-sum -> fail */
    vsqrtsd %xmm1, %xmm1, %xmm1   /* xmm1 = sqrt(diag-sum) */
    /* Store L[k][k] = sqrt(...) at A[k][k] */
    mov     %r13, %rax
    imul    %rbx, %rax
    add     %r13, %rax
    shl     $3, %rax
    add     %r12, %rax
    vmovsd  %xmm1, (%rax)         /* store diagonal */
    /* Save diag for later use (in xmm15) */
    vmovapd %xmm1, %xmm15

    /* Compute L[i][k] for i = k+1 .. n-1 */
    lea     1(%r13), %r14         /* r14 = i = k+1 */
.Lrow_loop:
    cmp     %rbx, %r14
    jge     .next_k

    /* Compute sum_{t<k} L[i][t] * L[k][t] */
    test    %r13, %r13
    jz      .no_row_sum

    /* Vectorized dot product: row i and row k, columns 0..k-1 */
    mov     %r13, %rcx            /* number of elements */
    mov     %r14, %rax
    imul    %rbx, %rax            /* i*n */
    shl     $3, %rax
    add     %r12, %rax            /* &A[i][0] */
    mov     %r13, %rdx
    imul    %rbx, %rdx
    shl     $3, %rdx
    add     %r12, %rdx            /* &A[k][0] */
    xor     %r8, %r8              /* offset */
    vxorpd  %ymm7, %ymm7, %ymm7   /* accumulator = 0 */

.Lrow_sum_loop:
    cmp     $4, %rcx
    jl      .row_sum_tail
    vmovupd (%rax,%r8,8), %ymm8
    vmovupd (%rdx,%r8,8), %ymm9
    vmulpd  %ymm8, %ymm9, %ymm10
    vaddpd  %ymm10, %ymm7, %ymm7
    add     $4, %r8
    sub     $4, %rcx
    jmp     .Lrow_sum_loop

.row_sum_tail:
    /* Reduce ymm7 */
    vhaddpd %ymm7, %ymm7, %ymm7
    vperm2f128 $1, %ymm7, %ymm7, %ymm8
    vaddpd  %ymm7, %ymm8, %ymm9
    vmovsd  %xmm9, %xmm10         /* sum (low 64 bits) */

    /* Tail */
    test    %rcx, %rcx
    jz      .row_sum_done
.row_tail_loop:
    vmovsd  (%rax,%r8,8), %xmm11
    vmovsd  (%rdx,%r8,8), %xmm12
    vmulsd  %xmm11, %xmm12, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    inc     %r8
    dec     %rcx
    jnz     .row_tail_loop
    jmp     .row_sum_done

.no_row_sum:
    vxorpd  %xmm10, %xmm10, %xmm10

.row_sum_done:
    /* Compute (A[i][k] - sum) / L[k][k] */
    /* Get A[i][k] */
    mov     %r14, %rax
    imul    %rbx, %rax
    add     %r13, %rax            /* i*n + k */
    shl     $3, %rax
    add     %r12, %rax
    vmovsd  (%rax), %xmm13        /* xmm13 = A[i][k] */
    vsubsd  %xmm10, %xmm13, %xmm13 /* (A - sum) */
    vdivsd  %xmm15, %xmm13, %xmm13 /* divide by L[k][k] */
    vmovsd  %xmm13, (%rax)        /* store L[i][k] */

    inc     %r14
    jmp     .Lrow_loop

.next_k:
    inc     %r13
    jmp     .Louter

.return_success:
    xor     %eax, %eax
    jmp     .done

.not_positive_definite:
    /* Return k+1 (k is in r13) */
    lea     1(%r13), %rax
    /* fall through to .done */

.done:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size cholesky, .-cholesky
