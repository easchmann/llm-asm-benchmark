/* x86-64 assembly implementation of gemver function */
.globl gemver

gemver:
    /* System V x86-64 calling convention:
       rdi = n
       rsi = alpha (double)
       rdx = beta (double)
       rcx = A
       r8 = u1
       r9 = v1
       rsp+8 = u2
       rsp+16 = v2
       rsp+24 = w
       rsp+32 = x
       rsp+40 = y
       rsp+48 = z
    */
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments to stack */
    mov %rdi, -8(%rbp)       /* n */
    movsd %xmm0, -16(%rbp)   /* alpha (xmm0) */
    movsd %xmm1, -24(%rbp)   /* beta (xmm1) */
    mov %rcx, -32(%rbp)      /* A */
    mov %r8, -40(%rbp)       /* u1 */
    mov %r9, -48(%rbp)       /* v1 */
    
    /* Get stack arguments (accounting for return address + rbp + 5 pushes = 48 bytes of overhead) */
    mov 16(%rbp), %rax       /* u2 */
    mov %rax, -56(%rbp)
    mov 24(%rbp), %rax       /* v2 */
    mov %rax, -64(%rbp)
    
    mov 32(%rbp), %rbx       /* w */
    mov 40(%rbp), %r12       /* x */
    mov 48(%rbp), %r13       /* y */
    mov 56(%rbp), %r14       /* z */
    
    mov -8(%rbp), %rdi       /* n into rdi for loop count */
    
    /* Phase 1: Update A = A + u1 * v1^T + u2 * v2^T */
    xor %r15, %r15           /* i = 0 */
.L_update_A_i:
    cmp %rdi, %r15
    jge .L_update_A_done
    
    xor %r10, %r10           /* j = 0 */
.L_update_A_j:
    cmp %rdi, %r10
    jge .L_update_A_i_next
    
    /* Calculate address: A[i*n+j] */
    mov -32(%rbp), %rax      /* A */
    mov %r15, %rcx
    imul %rdi, %rcx          /* i*n */
    add %r10, %rcx           /* i*n+j */
    imul $8, %rcx            /* (i*n+j)*8 */
    add %rax, %rcx           /* A + (i*n+j)*8 */
    
    movsd (%rcx), %xmm2      /* A[i*n+j] */
    
    /* Add u1[i] * v1[j] */
    mov -40(%rbp), %rax      /* u1 */
    movsd (%rax,%r15,8), %xmm3  /* u1[i] */
    mov -48(%rbp), %rax      /* v1 */
    movsd (%rax,%r10,8), %xmm4  /* v1[j] */
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    /* Add u2[i] * v2[j] */
    mov -56(%rbp), %rax      /* u2 */
    movsd (%rax,%r15,8), %xmm3  /* u2[i] */
    mov -64(%rbp), %rax      /* v2 */
    movsd (%rax,%r10,8), %xmm4  /* v2[j] */
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    /* Store back A[i*n+j] */
    mov -32(%rbp), %rax
    mov %r15, %rcx
    imul %rdi, %rcx
    add %r10, %rcx
    imul $8, %rcx
    add %rax, %rcx
    movsd %xmm2, (%rcx)
    
    inc %r10
    jmp .L_update_A_j
    
.L_update_A_i_next:
    inc %r15
    jmp .L_update_A_i
    
.L_update_A_done:
    
    /* Phase 2: x = x + beta * A^T * y + z */
    xor %r15, %r15           /* i = 0 */
.L_update_x_i:
    cmp %rdi, %r15
    jge .L_update_x_done
    
    movsd (%r12,%r15,8), %xmm2  /* x[i] */
    
    xor %r10, %r10           /* j = 0 */
    xorpd %xmm3, %xmm3       /* sum = 0 */
.L_update_x_j:
    cmp %rdi, %r10
    jge .L_update_x_j_done
    
    /* A[j*n+i] */
    mov -32(%rbp), %rax
    mov %r10, %rcx
    imul %rdi, %rcx
    add %r15, %rcx
    imul $8, %rcx
    add %rax, %rcx
    movsd (%rcx), %xmm4      /* A[j*n+i] */
    
    movsd (%r13,%r10,8), %xmm5  /* y[j] */
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r10
    jmp .L_update_x_j
    
.L_update_x_j_done:
    movsd -24(%rbp), %xmm4   /* beta */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    movsd (%r14,%r15,8), %xmm3  /* z[i] */
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%r12,%r15,8)  /* x[i] */
    
    inc %r15
    jmp .L_update_x_i
    
.L_update_x_done:
    
    /* Phase 3: w = w + alpha * A * x */
    xor %r15, %r15           /* i = 0 */
.L_update_w_i:
    cmp %rdi, %r15
    jge .L_update_w_done
    
    movsd (%rbx,%r15,8), %xmm2  /* w[i] */
    
    xor %r10, %r10           /* j = 0 */
    xorpd %xmm3, %xmm3       /* sum = 0 */
.L_update_w_j:
    cmp %rdi, %r10
    jge .L_update_w_j_done
    
    /* A[i*n+j] */
    mov -32(%rbp), %rax
    mov %r15, %rcx
    imul %rdi, %rcx
    add %r10, %rcx
    imul $8, %rcx
    add %rax, %rcx
    movsd (%rcx), %xmm4      /* A[i*n+j] */
    
    movsd (%r12,%r10,8), %xmm5  /* x[j] */
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r10
    jmp .L_update_w_j
    
.L_update_w_j_done:
    movsd -16(%rbp), %xmm4   /* alpha */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    movsd %xmm2, (%rbx,%r15,8)  /* w[i] */
    
    inc %r15
    jmp .L_update_w_i
    
.L_update_w_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    leave
    ret
