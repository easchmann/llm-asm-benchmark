/* atax.S */
    .text
    .globl atax
    .type atax, @function
atax:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Arguments:
       %rdi = m (long)
       %rsi = n (long)
       %rdx = A (const double *)
       %rcx = x (const double *)
       %r8  = y (double *)
       %r9  = tmp (double *)
    */

    /* Save Arguments */
    mov     %rdi, %r12          /* r12 = m */
    mov     %rsi, %r13          /* r13 = n */
    mov     %rdx, %r14          /* r14 = A */
    mov     %rcx, %r15          /* r15 = x */
    mov     %r8,  %rbx          /* rbx = y */
    mov     %r9,  %rax          /* rax = tmp */

    /* 1. Zero out y (n elements) */
    xorpd   %xmm0, %xmm0
    mov     %r13, %rcx          /* rcx = n (loop counter) */
    mov     %rbx, %rdi          /* rdi = y pointer */
    mov     %rcx, %rdx
    shr     $2, %rdx            /* rdx = n / 4 */
    je      .Lzero_tail_y
    
.Lzero_y_vec:
    movupd  %xmm0, (%rdi)
    movupd  %xmm0, 16(%rdi)
    add     $32, %rdi
    dec     %rdx
    jnz     .Lzero_y_vec

.Lzero_tail_y:
    mov     %rcx, %rdx
    and     $3, %rdx
    je      .Lzero_y_done

.Lzero_y_loop:
    movsd   %xmm0, (%rdi)
    add     $8, %rdi
    dec     %rdx
    jnz     .Lzero_y_loop

.Lzero_y_done:

    /* Main loop over i (rows) */
    mov     %r12, %r10          /* r10 = i (loop counter) */
    mov     %r15, %rsi          /* rsi = x_ptr (constant base) */
    mov     %r14, %rdi          /* rdi = A_ptr (advances) */

.Lrow_loop:
    test    %r10, %r10
    jz      .Lend               /* if m == 0 */

    /* Step 2: Compute tmp[i] = sum(A[i,:] * x) */
    xorpd   %xmm2, %xmm2        /* xmm2 = scalar sum (initialized to 0) */
    
    mov     %r13, %rcx          /* rcx = n */
    mov     %rcx, %rdx
    shr     $2, %rdx            /* rdx = n / 4 */
    
    /* Pointers for dot product */
    mov     %rdi, %r8           /* r8 = A_row_ptr */
    mov     %r15, %r9           /* r9 = x_ptr */

    test    %rdx, %rdx
    jz      .Ldot_tail
    
.Ldot_vec:
    /* Load A[i, 0:1] and x[0:1] */
    movupd  (%r8), %xmm0        /* A[0], A[1] */
    movupd  (%r9), %xmm1        /* x[0], x[1] */
    mulpd   %xmm1, %xmm0        /* A*x */
    
    /* Load A[i, 2:3] and x[2:3] */
    movupd  16(%r8), %xmm3      /* A[2], A[3] */
    movupd  16(%r9), %xmm4      /* x[2], x[3] */
    mulpd   %xmm4, %xmm3        /* A*x */
    
    /* Horizontal add into accumulator */
    addpd   %xmm3, %xmm0        /* Sum of products in pairs */
    addpd   %xmm0, %xmm2        /* Add to running accumulators */
    
    add     $32, %r8
    add     $32, %r9
    dec     %rdx
    jnz     .Ldot_vec

    /* Horizontal sum of xmm2 into xmm2[0] */
    movapd  %xmm2, %xmm0
    shufpd  $1, %xmm2, %xmm0    /* xmm0 = [hi, lo] */
    addsd   %xmm0, %xmm2        /* xmm2 = [lo+hi, ...] */
    movapd  %xmm2, %xmm3        /* Save scalar result into xmm3 */

    jmp     .Ldot_tail_check

.Ldot_tail:
    /* No vector loop executed, initialize scalar accum in xmm3 */
    xorpd   %xmm3, %xmm3
    movapd  %xmm2, %xmm3

.Ldot_tail_check:
    /* Check remaining elements for dot product */
    mov     %rcx, %rdx
    and     $3, %rdx
    je      .Ldot_done

.Ldot_loop:
    movsd   (%r8), %xmm0
    movsd   (%r9), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm3
    add     $8, %r8
    add     $8, %r9
    dec     %rdx
    jnz     .Ldot_loop

.Ldot_done:
    /* Store tmp[i] */
    mov     %rax, %rdx          /* Reload tmp pointer base (r9 was changed) */
    /* Note: tmp pointer must increment across rows, we need to manage it. */
    /* Wait, tmp_base was in rax. Let's use rsi to track the current tmp slot. */
    /* Actually, we have rsi set to x_base. Let's restructure slightly. */
    /* We will use a separate register for the current tmp slot. */
    
    /* RE-REGISTER MANAGEMENT:
       r12 = m
       r13 = n
       r14 = A_ptr (advances)
       r15 = x_base
       rbx = y_base
       rax = tmp_base (advances)
    */
    
    movsd   %xmm3, (%rax)       /* Store tmp[i] */
    add     $8, %rax            /* Increment tmp pointer */
    
    /* Step 3: y += A[i,:] * tmp[i] */
    /* xmm3 holds scalar value. Broadcast to all lanes for vectorization? */
    /* Standard SSE2 'unpck' or 'shuf' to broadcast. */
    unpcklpd %xmm3, %xmm3       /* xmm3 = [val, val] */
    
    mov     %rdi, %r8           /* r8 = A_row_ptr */
    mov     %rbx, %r9           /* r9 = y_ptr */
    
    mov     %r13, %rdx          /* rdx = n / 4 */
    shr     $2, %rdx
    je      .Laxpy_tail

.Laxpy_vec:
    /* y += A * scalar */
    movupd  (%r9), %xmm0        /* Load y[0:1] */
    movupd  16(%r9), %xmm1      /* Load y[2:3] */
    
    movupd  (%r8), %xmm2        /* Load A[0:1] */
    mulpd   %xmm3, %xmm2        /* A * val */
    
    movupd  16(%r8), %xmm4      /* Load A[2:3] */
    mulpd   %xmm3, %xmm4        /* A * val */
    
    addpd   %xmm2, %xmm0        /* y += A*val */
    addpd   %xmm4, %xmm1        /* y += A*val */
    
    movupd  %xmm0, (%r9)        /* Store y[0:1] */
    movupd  %xmm1, 16(%r9)      /* Store y[2:3] */
    
    add     $32, %r8
    add     $32, %r9
    dec     %rdx
    jnz     .Laxpy_vec

.Laxpy_tail:
    mov     %r13, %rdx
    and     $3, %rdx
    je      .Laxpy_done

.Laxpy_loop:
    movsd   (%r8), %xmm0
    mulsd   %xmm3, %xmm0
    addsd   %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rdx
    jnz     .Laxpy_loop

.Laxpy_done:

    /* Prepare for next row */
    add     %r13, %rdi          /* A_ptr += n (doubles) => + n*8 bytes */
    /* Wait, I need to scale the add by 8. */
    /* Loop back usually expects byte offsets or scaled pointers. */
    /* rdi starts at A_base. After processing row, we need to advance rdi by n*8. */
    
    mov     %r13, %r11
    shl     $3, %r11            /* n * 8 */
    add     %r11, %rdi          /* A_ptr += n*8 bytes */
    
    dec     %r10
    jnz     .Lrow_loop

.Lend:
    /* Restore registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
