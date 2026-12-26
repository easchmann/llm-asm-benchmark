/* x86-64 assembly implementation of gemver function */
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
stack[0] = w
stack[8] = x
stack[16] = y
stack[24] = z
*/

gemver:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $32, %rsp
    
    /* Save parameters */
    mov %rdi, %r12               /* r12 = n */
    movsd %xmm0, -8(%rbp)        /* alpha on stack */
    movsd %xmm1, -16(%rbp)       /* beta on stack */
    mov %rsi, %r13               /* r13 = A */
    mov %rdx, %r14               /* r14 = u1 */
    mov %rcx, %r15               /* r15 = v1 */
    mov %r8, %rbx                /* rbx = u2 */
    
    /* Get w, x, y, z from stack */
    mov 16(%rbp), %r8            /* r8 = w */
    mov 24(%rbp), %r9            /* r9 = x */
    mov 32(%rbp), %r10           /* r10 = y */
    mov 40(%rbp), %r11           /* r11 = z */
    
    /* Preserve r9 (v2) - it's in r9 from calling convention */
    /* Actually r9 contains v2 from calling convention, let me reorganize */
    mov %r9, %rax                /* rax = v2 (from calling convention r9) */
    mov 16(%rbp), %r9            /* r9 = w */
    mov 24(%rbp), %r10           /* r10 = x */
    mov 32(%rbp), %r11           /* r11 = y */
    mov 40(%rbp), %r8            /* r8 = z */
    
    /* Now: r12=n, r13=A, r14=u1, r15=v1, rbx=u2, rax=v2, r9=w, r10=x, r11=y, r8=z */
    
    /*
    Step 1: A[i][j] <- A[i][j] + u1[i] * v1[j] + u2[i] * v2[j]
    */
    xor %rcx, %rcx               /* i = 0 */
    
.loop1_i:
    cmp %r12, %rcx
    jge .loop1_done
    
    movsd (%r14, %rcx, 8), %xmm2 /* xmm2 = u1[i] */
    movsd (%rbx, %rcx, 8), %xmm3 /* xmm3 = u2[i] */
    
    xor %rdx, %rdx               /* j = 0 */
    
.loop1_j:
    cmp %r12, %rdx
    jge .loop1_j_done
    
    movsd (%r15, %rdx, 8), %xmm4 /* xmm4 = v1[j] */
    movsd (%rax, %rdx, 8), %xmm5 /* xmm5 = v2[j] */
    
    movsd (%r13, %rdx, 8), %xmm6 /* xmm6 = A[i*n+j] */
    
    movsd %xmm2, %xmm7
    mulsd %xmm4, %xmm7          /* u1[i] * v1[j] */
    movsd %xmm3, %xmm14
    mulsd %xmm5, %xmm14         /* u2[i] * v2[j] */
    addsd %xmm7, %xmm6
    addsd %xmm14, %xmm6
    movsd %xmm6, (%r13, %rdx, 8)
    
    add $1, %rdx
    jmp .loop1_j
    
.loop1_j_done:
    add %r12, %r13               /* A += n (next row) */
    add $1, %rcx
    jmp .loop1_i
    
.loop1_done:
    /* Restore A pointer */
    mov 16(%rbp), %r13           /* r13 = A again */
    
    /*
    Step 2: x[i] <- x[i] + beta * sum over j of A[j][i] * y[j]
    */
    movsd -16(%rbp), %xmm0       /* xmm0 = beta */
    
    xor %rcx, %rcx               /* i = 0 */
    
.loop2_i:
    cmp %r12, %rcx
    jge .loop2_done
    
    xorpd %xmm1, %xmm1          /* sum = 0 */
    mov $0, %rdx                /* j = 0 */
    
.loop2_j:
    cmp %r12, %rdx
    jge .loop2_j_done
    
    /* A[j][i] = A[j*n + i] */
    mov %rdx, %rsi
    imul %r12, %rsi
    add %rcx, %rsi
    movsd (%r13, %rsi, 8), %xmm2 /* xmm2 = A[j][i] */
    
    movsd (%r11, %rdx, 8), %xmm3 /* xmm3 = y[j] */
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1          /* sum += A[j][i] * y[j] */
    
    add $1, %rdx
    jmp .loop2_j
    
.loop2_j_done:
    mulsd %xmm0, %xmm1          /* sum *= beta */
    movsd (%r10, %rcx, 8), %xmm2 /* xmm2 = x[i] */
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r10, %rcx, 8)
    
    add $1, %rcx
    jmp .loop2_i
    
.loop2_done:
    
    /*
    Step 3: x[i] <- x[i] + z[i]
    */
    xor %rcx, %rcx               /* i = 0 */
    
.loop3_i:
    cmp %r12, %rcx
    jge .loop3_done
    
    movsd (%r10, %rcx, 8), %xmm1 /* xmm1 = x[i] */
    movsd (%r8, %rcx, 8), %xmm2  /* xmm2 = z[i] */
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r10, %rcx, 8)
    
    add $1, %rcx
    jmp .loop3_i
    
.loop3_done:
    
    /*
    Step 4: w[i] <- w[i] + alpha * sum over j of A[i][j] * x[j]
    */
    movsd -8(%rbp), %xmm0        /* xmm0 = alpha */
    
    xor %rcx, %rcx               /* i = 0 */
    
.loop4_i:
    cmp %r12, %rcx
    jge .loop4_done
    
    xorpd %xmm1, %xmm1          /* sum = 0 */
    mov $0, %rdx                /* j = 0 */
    
.loop4_j:
    cmp %r12, %rdx
    jge .loop4_j_done
    
    /* A[i][j] = A[i*n + j] */
    mov %rcx, %rsi
    imul %r12, %rsi
    add %rdx, %rsi
    movsd (%r13, %rsi, 8), %xmm2 /* xmm2 = A[i][j] */
    
    movsd (%r10, %rdx, 8), %xmm3 /* xmm3 = x[j] */
    
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1          /* sum += A[i][j] * x[j] */
    
    add $1, %rdx
    jmp .loop4_j
    
.loop4_j_done:
    mulsd %xmm0, %xmm1          /* sum *= alpha */
    movsd (%r9, %rcx, 8), %xmm2  /* xmm2 = w[i] */
    addsd %xmm1, %xmm2
    movsd %xmm2, (%r9, %rcx, 8)
    
    add $1, %rcx
    jmp .loop4_i
    
.loop4_done:
    
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
