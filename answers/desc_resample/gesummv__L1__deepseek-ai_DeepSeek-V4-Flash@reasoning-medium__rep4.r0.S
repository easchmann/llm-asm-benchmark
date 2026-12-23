/* gesummv: tmp[i] = sum_j A[i][j] * x[j]; 
            y[i] = sum_j B[i][j] * x[j];
            y[i] = alpha * tmp[i] + beta * y[i]  */

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    /* Arguments:
       rdi = n
       xmm0 = alpha
       xmm1 = beta
       rsi = A (n x n, row-major)
       rdx = B (n x n, row-major)
       rcx = tmp
       r8  = x
       r9  = y
    */

    /* Outer loop over rows i = 0 .. n-1 */
    xorl %r10d, %r10d          /* i = 0 */
.Lrow_loop:
    cmpq %r10, %rdi            /* if i >= n, exit */
    jge .Ldone

    /* Initialize accumulators for row i */
    xorpd %xmm2, %xmm2         /* tmp_acc = 0 */
    xorpd %xmm3, %xmm3         /* y_acc   = 0 */
    xorl %r11d, %r11d          /* j = 0 */

.Lcol_loop:
    /* Check if n - j >= 2 */
    movq %rdi, %rax
    subq %r11, %rax
    cmpq $2, %rax
    jl .Lcol_scalar            /* fewer than 2 remaining, go scalar */

    /* Vector iteration: 2 doubles at a time */
    movupd (%rsi, %r11, 8), %xmm4   /* A[i][j], A[i][j+1] */
    movupd (%rdx, %r11, 8), %xmm5   /* B[i][j], B[i][j+1] */
    movupd (%r8, %r11, 8), %xmm6    /* x[j], x[j+1]        */

    movapd %xmm6, %xmm7
    mulpd %xmm4, %xmm7              /* A * x */
    addpd %xmm7, %xmm2              /* tmp_acc += A*x */

    movapd %xmm6, %xmm7
    mulpd %xmm5, %xmm7              /* B * x */
    addpd %xmm7, %xmm3              /* y_acc += B*x */

    addq $2, %r11
    jmp .Lcol_loop

.Lcol_scalar:
    /* Handle remaining elements one by one (at most 1) */
    cmpq %r11, %rdi               /* if j >= n, done with this row */
    jle .Lcol_done

    movsd (%rsi, %r11, 8), %xmm4  /* A[i][j] */
    movsd (%rdx, %r11, 8), %xmm5  /* B[i][j] */
    movsd (%r8, %r11, 8), %xmm6   /* x[j]    */

    movsd %xmm4, %xmm7
    mulsd %xmm6, %xmm7            /* A*x */
    addsd %xmm7, %xmm2            /* tmp_acc += A*x */

    movsd %xmm5, %xmm7
    mulsd %xmm6, %xmm7            /* B*x */
    addsd %xmm7, %xmm3            /* y_acc += B*x */

    incq %r11
    jmp .Lcol_scalar

.Lcol_done:
    /* Sum the two partial sums in xmm2 and xmm3 */
    pxor %xmm4, %xmm4
    unpckhpd %xmm2, %xmm4         /* xmm4[0] = high half of tmp_acc */
    addsd %xmm2, %xmm4            /* xmm4[0] = tmp_acc total */
    movsd %xmm4, %xmm2

    pxor %xmm4, %xmm4
    unpckhpd %xmm3, %xmm4         /* xmm4[0] = high half of y_acc */
    addsd %xmm3, %xmm4            /* xmm4[0] = y_acc total */
    movsd %xmm4, %xmm3

    /* tmp[i] = tmp_acc */
    movsd %xmm2, (%rcx)

    /* y[i] = alpha * tmp + beta * y */
    mulsd %xmm0, %xmm2            /* alpha * tmp */
    mulsd %xmm1, %xmm3            /* beta * y */
    addsd %xmm2, %xmm3            /* result */
    movsd %xmm3, (%r9)

    /* Advance pointers to next row */
    addq $8, %rcx                 /* tmp++ */
    addq $8, %r9                  /* y++   */
    movq %rdi, %rax
    shlq $3, %rax                 /* rax = n * 8 */
    addq %rax, %rsi               /* A += n*8 */
    addq %rax, %rdx               /* B += n*8 */

    incq %r10                     /* i++ */
    jmp .Lrow_loop

.Ldone:
    ret
    .size gesummv, .-gesummv
