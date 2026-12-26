.globl gemver
.type gemver, @function

/*
 * void gemver(long n, double alpha, double beta, double *A,
 *             const double *u1, const double *v1, const double *u2,
 *             const double *v2, double *w, double *x,
 *             const double *y, const double *z)
 */

gemver:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 48

    /* Load stack arguments */
    mov r12, [rsp+16]        /* u2 */
    mov r13, [rsp+24]        /* v2 */
    mov r14, [rsp+32]        /* w */
    mov r15, [rsp+40]        /* x */
    mov rbx, [rsp+48]        /* y */
    mov r10, [rsp+56]        /* z */

    /* rdi = n, rsi = &alpha, rdx = &beta, rcx = A, r8 = u1, r9 = v1 */

    movapd xmm0, [rsi]       /* alpha */
    movapd xmm1, [rdx]       /* beta */

    mov r11, rdi             /* r11 = n */

    /* ---- Step 1: A += outer(u1,v1) + outer(u2,v2) ---- */
    mov rax, 0
.L_step1_i:
    cmp rax, r11
    jge .L_step1_done

    /* Load u1[i] and broadcast */
    movsd xmm2, [r8 + rax*8]
    movsd xmm3, [r12 + rax*8]
    /* Broadcast: swap and insert */
    /* Use: movhlps doesn't work for 64-bit. Use shufpd with self */
    /* Actually, let's just use two separate scalar multiplies */
    
    /* Row pointer */
    lea r10, [rcx + rax*r11*8]
    mov rbp, 0

.L_step1_j:
    cmp rbp, r11
    jge .L_step1_j_done

    /* Load A[i*n+j] */
    movapd xmm4, [r10 + rbp*8]

    /* Compute u1[i]*v1[j] as scalar, add to both halves won't work since
       A[i*n+j] is a single double. Wait - A[i*n+j] is a single double!
       Not a SIMD pair. Let me reconsider. */
    
    /* Each element of A is a single double. So we should use scalar operations. */
    /* Let me redo this with scalar operations. */
    
    movsd xmm5, [r8 + rax*8]       /* u1[i] */
    movsd xmm6, [r9 + rbp*8]       /* v1[j] */
    mulsd xmm5, xmm6
    
    movsd xmm7, [r12 + rax*8]      /* u2[i] */
    movsd xmm8, [r13 + rbp*8]      /* v2[j] */
    mulsd xmm7, xmm8
    
    addsd xmm5, xmm7
    addsd xmm4, xmm5
    movsd [r10 + rbp*8], xmm4

    inc rbp
    jmp .L_step1_j

.L_step1_j_done:
    inc rax
    jmp .L_step1_i

.L_step1_done:

    /* ---- Step 2: x = x + beta * (A^T * y) + z ---- */
    mov rax, 0
.L_step2_i:
    cmp rax, r11
    jge .L_step2_done

    /* Compute (A^T * y)[i] = sum_j A[j*n+i] * y[j] */
    xorpd xmm4, xmm4
    mov rbp, 0
.L_step2_j:
    cmp rbp, r11
    jge .L_step2_j_done

    movsd xmm5, [rcx + rbp*r11*8 + rax*8]  /* A[j][i] */
    movsd xmm6, [rbx + rbp*8]               /* y[j] */
    mulsd xmm5, xmm6
    addsd xmm4, xmm5

    inc rbp
    jmp .L_step2_j

.L_step2_j_done:
    /* x[i] = x[i] + z[i] + beta * (A^T*y)[i] */
    movsd xmm5, [r15 + rax*8]   /* x[i] */
    movsd xmm6, [r10 + rax*8]   /* z[i] */
    addsd xmm5, xmm6
    mulsd xmm4, xmm1             /* beta * (A^T*y)[i] */
    addsd xmm5, xmm4
    movsd [r15 + rax*8], xmm5

    inc rax
    jmp .L_step2_i

.L_step2_done:

    /* ---- Step 3: w = w + alpha * (A * x) ---- */
    mov rax, 0
.L_step3_i:
    cmp rax, r11
    jge .L_step3_done

    /* Compute (A * x)[i] = sum_j A[i*n+j] * x[j] */
    xorpd xmm4, xmm4
    lea r10, [rcx + rax*r11*8]
    mov rbp, 0
.L_step3_j:
    cmp rbp, r11
    jge .L_step3_j_done

    movsd xmm5, [r10 + rbp*8]   /* A[i][j] */
    movsd xmm6, [r15 + rbp*8]   /* x[j] */
    mulsd xmm5, xmm6
    addsd xmm4, xmm5

    inc rbp
    jmp .L_step3_j

.L_step3_j_done:
    /* w[i] = w[i] + alpha * (A*x)[i] */
    movsd xmm5, [r14 + rax*8]   /* w[i] */
    mulsd xmm4, xmm0             /* alpha * (A*x)[i] */
    addsd xmm5, xmm4
    movsd [r14 + rax*8], xmm5

    inc rax
    jmp .L_step3_i

.L_step3_done:

    add rsp, 48
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.size gemver, .-gemver
