/* x86-64 assembly implementation of gemver function */
.globl gemver

gemver:
    /* rdi = n
       rsi = alpha (double in xmm0)
       rdx = beta (double in xmm1)
       rcx = A
       r8 = u1
       r9 = v1
       rax (on stack at 8) = u2
       rdx (on stack at 16) = v2
       rcx (on stack at 24) = w
       r8 (on stack at 32) = x
       r9 (on stack at 40) = y
       rax (on stack at 48) = z
    */
    
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    /* Save arguments */
    mov %rdi, -8(%rbp)      /* n */
    movsd %xmm0, -16(%rbp)  /* alpha */
    movsd %xmm1, -24(%rbp)  /* beta */
    mov %rcx, -32(%rbp)     /* A */
    mov %r8, -40(%rbp)      /* u1 */
    mov %r9, -48(%rbp)      /* v1 */
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)     /* u2 */
    mov 24(%rbp), %rax
    mov %rax, -64(%rbp)     /* v2 */
    mov 32(%rbp), %rbx      /* w */
    mov 40(%rbp), %r12      /* x */
    mov 48(%rbp), %r13      /* y */
    mov 56(%rbp), %r14      /* z */
    
    mov -8(%rbp), %rdi      /* n */
    
    /* First: Update A = A + u1 * v1^T + u2 * v2^T */
    /* For each i from 0 to n-1:
         For each j from 0 to n-1:
           A[i*n+j] += u1[i] * v1[j] + u2[i] * v2[j]
    */
    
    xor %r15, %r15          /* i = 0 */
.L_update_A_i:
    cmp %rdi, %r15
    jge .L_update_A_done
    
    xor %r14, %r14          /* j = 0 */
.L_update_A_j:
    cmp %rdi, %r14
    jge .L_update_A_i_next
    
    mov -32(%rbp), %rax     /* A */
    mov %r15, %rcx
    imul %rdi, %rcx
    add %r14, %rcx
    imul $8, %rcx
    
    movsd (%rax,%rcx), %xmm2    /* A[i*n+j] */
    
    mov -40(%rbp), %rax     /* u1 */
    movsd (%rax,%r15,8), %xmm3  /* u1[i] */
    
    mov -48(%rbp), %rax     /* v1 */
    movsd (%rax,%r14,8), %xmm4  /* v1[j] */
    
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    mov -56(%rbp), %rax     /* u2 */
    movsd (%rax,%r15,8), %xmm3  /* u2[i] */
    
    mov -64(%rbp), %rax     /* v2 */
    movsd (%rax,%r14,8), %xmm4  /* v2[j] */
    
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2
    
    mov -32(%rbp), %rax     /* A */
    mov %r15, %rcx
    imul %rdi, %rcx
    add %r14, %rcx
    imul $8, %rcx
    
    movsd %xmm2, (%rax,%rcx)
    
    inc %r14
    jmp .L_update_A_j
    
.L_update_A_i_next:
    inc %r15
    jmp .L_update_A_i
    
.L_update_A_done:
    
    /* Second: x = x + beta * A^T * y + z */
    xor %r15, %r15          /* i = 0 */
.L_update_x_i:
    cmp %rdi, %r15
    jge .L_update_x_done
    
    mov %r12, %rax          /* x */
    movsd (%rax,%r15,8), %xmm2  /* x[i] */
    
    xor %r14, %r14          /* j = 0 */
    xorpd %xmm3, %xmm3      /* sum = 0 */
.L_update_x_j:
    cmp %rdi, %r14
    jge .L_update_x_j_done
    
    mov -32(%rbp), %rax     /* A */
    mov %r14, %rcx
    imul %rdi, %rcx
    add %r15, %rcx
    imul $8, %rcx
    
    movsd (%rax,%rcx), %xmm4    /* A[j*n+i] */
    
    mov %r13, %rax          /* y */
    movsd (%rax,%r14,8), %xmm5  /* y[j] */
    
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r14
    jmp .L_update_x_j
    
.L_update_x_j_done:
    movsd -24(%rbp), %xmm4  /* beta */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    mov %r14, %rax          /* scratch */
    mov 56(%rbp), %rax      /* z */
    movsd (%rax,%r15,8), %xmm3  /* z[i] */
    addsd %xmm3, %xmm2
    
    mov %r12, %rax          /* x */
    movsd %xmm2, (%rax,%r15,8)
    
    inc %r15
    jmp .L_update_x_i
    
.L_update_x_done:
    
    /* Third: w = w + alpha * A * x */
    xor %r15, %r15          /* i = 0 */
.L_update_w_i:
    cmp %rdi, %r15
    jge .L_update_w_done
    
    mov %rbx, %rax          /* w */
    movsd (%rax,%r15,8), %xmm2  /* w[i] */
    
    xor %r14, %r14          /* j = 0 */
    xorpd %xmm3, %xmm3      /* sum = 0 */
.L_update_w_j:
    cmp %rdi, %r14
    jge .L_update_w_j_done
    
    mov -32(%rbp), %rax     /* A */
    mov %r15, %rcx
    imul %rdi, %rcx
    add %r14, %rcx
    imul $8, %rcx
    
    movsd (%rax,%rcx), %xmm4    /* A[i*n+j] */
    
    mov %r12, %rax          /* x */
    movsd (%rax,%r14,8), %xmm5  /* x[j] */
    
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm3
    
    inc %r14
    jmp .L_update_w_j
    
.L_update_w_j_done:
    movsd -16(%rbp), %xmm4  /* alpha */
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    mov %rbx, %rax          /* w */
    movsd %xmm2, (%rax,%r15,8)
    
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
