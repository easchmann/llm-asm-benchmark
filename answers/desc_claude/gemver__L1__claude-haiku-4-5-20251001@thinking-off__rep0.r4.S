.globl gemver
.type gemver, @function

/*
void gemver(long n, double alpha, double beta, double *A, const double *u1, 
            const double *v1, const double *u2, const double *v2, double *w, 
            double *x, const double *y, const double *z)

Calling convention (System V AMD64 ABI):
rdi = n
xmm0 = alpha
xmm1 = beta
rsi = A
rdx = u1
rcx = v1
r8 = u2
r9 = v2
stack[8] = w
stack[16] = x
stack[24] = y
stack[32] = z
*/

gemver:
    push %rbp
    mov %rsp, %rbp
    sub $32, %rsp
    
    /* Save parameters on stack (using only stack, no callee-saved regs) */
    mov %rdi, -8(%rbp)           /* n */
    movsd %xmm0, -16(%rbp)       /* alpha */
    movsd %xmm1, -24(%rbp)       /* beta */
    mov %rsi, -32(%rbp)          /* A */
    
    /* Get w, x, y, z from original stack */
    mov 16(%rbp), %rax           /* w */
    mov 24(%rbp), %r10           /* x */
    mov 32(%rbp), %r11           /* y */
    mov 40(%rbp), %r12           /* z */
    
    /* Save w, x, y, z pointers */
    mov %rax, -40(%rbp)
    mov %r10, -48(%rbp)
    mov %r11, -56(%rbp)
    mov %r12, -64(%rbp)
    
    /* Also save u1, v1, u2, v2 */
    mov %rdx, -72(%rbp)          /* u1 */
    mov %rcx, -80(%rbp)          /* v1 */
    mov %r8, -88(%rbp)           /* u2 */
    mov %r9, -96(%rbp)           /* v2 */
    
    /*
    Step 1: A[i][j] <- A[i][j] + u1[i] * v1[j] + u2[i] * v2[j]
    */
    xor %rcx, %rcx               /* i = 0 */
    
.loop1_i:
    mov -8(%rbp), %rdi
    cmp %rdi, %rcx
    jge .loop1_done
    
    mov -72(%rbp), %rsi          /* u1 */
    movsd (%rsi, %rcx, 8), %xmm2 /* xmm2 = u1[i] */
    
    mov -88(%rbp), %rsi          /* u2 */
    movsd (%rsi, %rcx, 8), %xmm3 /* xmm3 = u2[i] */
    
    xor %rdx, %rdx               /* j = 0 */
    
.loop1_j:
    mov -8(%rbp), %rdi
    cmp %rdi, %rdx
    jge .loop1_j_done
    
    mov -80(%rbp), %rsi          /* v1 */
    movsd (%rsi, %rdx, 8), %xmm4 /* xmm4 = v1[j] */
    
    mov -96(%rbp), %rsi          /* v2 */
    movsd (%rsi, %rdx, 8), %xmm5 /* xmm5 = v2[j] */
    
    /* A[i*n + j] */
    mov %rcx, %rax
    mov -8(%rbp), %rdi
    imul %rdi, %rax
    add %rdx, %rax
    
    mov -32(%rbp), %rsi          /* A */
    movsd (%rsi, %rax, 8), %xmm6 /* xmm6 = A[i*n+j] */
    
    movapd %xmm2, %xmm7
    mulsd %xmm4, %xmm7          /* u1[i] * v1[j] */
    movapd %xmm3, %xmm8
    mulsd %xmm5, %xmm8          /* u2[i] * v2[j] */
    addsd %xmm7, %xmm6
    addsd %xmm8, %xmm6
    movsd %xmm6, (%rsi, %rax, 8)
    
    add $1, %rdx
    jmp .loop1_j
    
.loop1_j_done:
    add $1, %rcx
    jmp .loop1_i
    
.loop1_done:
    
    /*
    Step 2: x[i] <- x[i] + beta * sum over j of A[j][i] * y[j]
    */
    movsd -24(%rbp), %xmm0       /* beta */
    
    xor %rcx, %rcx               /* i = 0 */
    
.loop2_i:
    mov -8(%rbp), %rdi
    cmp %rdi, %rcx
    jge .loop2_done
    
    xorpd %xmm1, %xmm1          /* sum = 0 */
    xor %rdx, %rdx               /* j = 0 */
    
.loop2_j:
    mov -8(%rbp), %rdi
    cmp %rdi, %rdx
    jge .loop2_j_done
    
    /* A[j][i] = A[j*n + i] */
    mov %rdx, %rax
    mov -8(%rbp), %rdi
    imul %rdi, %rax
    add %rcx, %rax
    
    mov -32(%rbp), %rsi          /* A */
    movsd (%rsi, %rax, 8), %xmm2 /* xmm2 = A[j][i] */
    
    mov -56(%rbp), %rsi          /* y */
    movsd (%rsi, %rdx, 8), %xmm3 /* xmm3 = y[j] */
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1          /* sum += A[j][i] * y[j] */
    
    add $1, %rdx
    jmp .loop2_j
    
.loop2_j_done:
    mulsd %xmm0, %xmm1          /* sum *= beta */
    mov -48(%rbp), %rsi          /* x */
    movsd (%rsi, %rcx, 8), %xmm2 /* xmm2 = x[i] */
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rsi, %rcx, 8)
    
    add $1, %rcx
    jmp .loop2_i
    
.loop2_done:
    
    /*
    Step 3: x[i] <- x[i] + z[i]
    */
    xor %rcx, %rcx               /* i = 0 */
    
.loop3_i:
    mov -8(%rbp), %rdi
    cmp %rdi, %rcx
    jge .loop3_done
    
    mov -48(%rbp), %rsi          /* x */
    movsd (%rsi, %rcx, 8), %xmm1 /* xmm1 = x[i] */
    
    mov -64(%rbp), %rsi          /* z */
    movsd (%rsi, %rcx, 8), %xmm2 /* xmm2 = z[i] */
    
    addsd %xmm2, %xmm1
    
    mov -48(%rbp), %rsi          /* x */
    movsd %xmm1, (%rsi, %rcx, 8)
    
    add $1, %rcx
    jmp .loop3_i
    
.loop3_done:
    
    /*
    Step 4: w[i] <- w[i] + alpha * sum over j of A[i][j] * x[j]
    */
    movsd -16(%rbp), %xmm0       /* alpha */
    
    xor %rcx, %rcx               /* i = 0 */
    
.loop4_i:
    mov -8(%rbp), %rdi
    cmp %rdi, %rcx
    jge .loop4_done
    
    xorpd %xmm1, %xmm1          /* sum = 0 */
    xor %rdx, %rdx               /* j = 0 */
    
.loop4_j:
    mov -8(%rbp), %rdi
    cmp %rdi, %rdx
    jge .loop4_j_done
    
    /* A[i][j] = A[i*n + j] */
    mov %rcx, %rax
    mov -8(%rbp), %rdi
    imul %rdi, %rax
    add %rdx, %rax
    
    mov -32(%rbp), %rsi          /* A */
    movsd (%rsi, %rax, 8), %xmm2 /* xmm2 = A[i][j] */
    
    mov -48(%rbp), %rsi          /* x */
    movsd (%rsi, %rdx, 8), %xmm3 /* xmm3 = x[j] */
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1          /* sum += A[i][j] * x[j] */
    
    add $1, %rdx
    jmp .loop4_j
    
.loop4_j_done:
    mulsd %xmm0, %xmm1          /* sum *= alpha */
    mov -40(%rbp), %rsi          /* w */
    movsd (%rsi, %rcx, 8), %xmm2 /* xmm2 = w[i] */
    addsd %xmm1, %xmm2
    movsd %xmm2, (%rsi, %rcx, 8)
    
    add $1, %rcx
    jmp .loop4_i
    
.loop4_done:
    
    mov %rbp, %rsp
    pop %rbp
    ret
