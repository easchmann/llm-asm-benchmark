.globl gemver
.text
.align 16
gemver:
    /* Arguments (System V AMD64 ABI):
       rdi = n
       xmm0 = alpha (double)
       xmm1 = beta (double)
       rsi = A
       rdx = u1
       rcx = v1
       r8 = u2
       r9 = v2
       Stack (before call): w, x, y, z
    */
    
    push %rbp
    mov %rsp, %rbp
    
    /* Save callee-saved registers we'll use */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp    /* Space for alpha and beta */
    
    mov %rdi, %r12            /* r12 = n */
    movsd %xmm0, -48(%rbp)    /* save alpha */
    movsd %xmm1, -56(%rbp)    /* save beta */
    
    /* Stack arguments: offset from rbp */
    /* rbp+8 = return address
       rbp+16 = w
       rbp+24 = x
       rbp+32 = y
       rbp+40 = z
    */
    mov 16(%rbp), %r13        /* r13 = w */
    mov 24(%rbp), %r14        /* r14 = x */
    mov 32(%rbp), %r15        /* r15 = y */
    mov 40(%rbp), %rbx        /* rbx = z */
    
    /* Step 1: A = A + u1*v1^T */
    xor %r10, %r10            /* r10 = i */
.L_u1v1_i:
    cmp %r12, %r10
    jge .L_u1v1_done
    
    movsd (%rdx, %r10, 8), %xmm2  /* xmm2 = u1[i] */
    
    xor %r11, %r11            /* r11 = j */
.L_u1v1_j:
    cmp %r12, %r11
    jge .L_u1v1_j_done
    
    movsd (%rcx, %r11, 8), %xmm3  /* xmm3 = v1[j] */
    mulsd %xmm2, %xmm3           /* xmm3 = u1[i] * v1[j] */
    
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax                /* rax = i*n + j */
    addsd (%rsi, %rax, 8), %xmm3  /* xmm3 += A[i*n+j] */
    movsd %xmm3, (%rsi, %rax, 8)  /* A[i*n+j] = result */
    
    inc %r11
    jmp .L_u1v1_j
.L_u1v1_j_done:
    inc %r10
    jmp .L_u1v1_i
.L_u1v1_done:
    
    /* Step 1b: A = A + u2*v2^T */
    xor %r10, %r10            /* r10 = i */
.L_u2v2_i:
    cmp %r12, %r10
    jge .L_u2v2_done
    
    movsd (%r8, %r10, 8), %xmm2   /* xmm2 = u2[i] */
    
    xor %r11, %r11            /* r11 = j */
.L_u2v2_j:
    cmp %r12, %r11
    jge .L_u2v2_j_done
    
    movsd (%r9, %r11, 8), %xmm3   /* xmm3 = v2[j] */
    mulsd %xmm2, %xmm3            /* xmm3 = u2[i] * v2[j] */
    
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax                 /* rax = i*n + j */
    addsd (%rsi, %rax, 8), %xmm3   /* xmm3 += A[i*n+j] */
    movsd %xmm3, (%rsi, %rax, 8)   /* A[i*n+j] = result */
    
    inc %r11
    jmp .L_u2v2_j
.L_u2v2_j_done:
    inc %r10
    jmp .L_u2v2_i
.L_u2v2_done:
    
    /* Step 2: x = x + beta*A^T*y + z */
    xor %r10, %r10            /* r10 = i */
.L_step2_i:
    cmp %r12, %r10
    jge .L_step2_done
    
    pxor %xmm4, %xmm4         /* xmm4 = 0 (accumulator for A^T*y) */
    
    xor %r11, %r11            /* r11 = j */
.L_step2_j:
    cmp %r12, %r11
    jge .L_step2_j_done
    
    mov %r11, %rax
    imul %r12, %rax
    add %r10, %rax                /* rax = j*n + i (A^T[i,j] = A[j,i]) */
    movsd (%rsi, %rax, 8), %xmm5  /* xmm5 = A[j*n+i] */
    movsd (%r15, %r11, 8), %xmm6  /* xmm6 = y[j] */
    mulsd %xmm6, %xmm5            /* xmm5 = A[j*n+i] * y[j] */
    addsd %xmm5, %xmm4            /* accumulate */
    
    inc %r11
    jmp .L_step2_j
.L_step2_j_done:
    
    movsd -56(%rbp), %xmm2        /* xmm2 = beta */
    mulsd %xmm2, %xmm4            /* xmm4 = beta * (A^T*y)[i] */
    movsd (%rbx, %r10, 8), %xmm5  /* xmm5 = z[i] */
    addsd %xmm5, %xmm4            /* xmm4 = beta*A^T*y + z[i] */
    addsd (%r14, %r10, 8), %xmm4  /* xmm4 += x[i] */
    movsd %xmm4, (%r14, %r10, 8)  /* x[i] = result */
    
    inc %r10
    jmp .L_step2_i
.L_step2_done:
    
    /* Step 3: w = w + alpha*A*x */
    xor %r10, %r10            /* r10 = i */
.L_step3_i:
    cmp %r12, %r10
    jge .L_step3_done
    
    pxor %xmm4, %xmm4         /* xmm4 = 0 (accumulator for A*x) */
    
    xor %r11, %r11            /* r11 = j */
.L_step3_j:
    cmp %r12, %r11
    jge .L_step3_j_done
    
    mov %r10, %rax
    imul %r12, %rax
    add %r11, %rax                /* rax = i*n + j */
    movsd (%rsi, %rax, 8), %xmm5  /* xmm5 = A[i*n+j] */
    movsd (%r14, %r11, 8), %xmm6  /* xmm6 = x[j] */
    mulsd %xmm6, %xmm5            /* xmm5 = A[i*n+j] * x[j] */
    addsd %xmm5, %xmm4            /* accumulate */
    
    inc %r11
    jmp .L_step3_j
.L_step3_j_done:
    
    movsd -48(%rbp), %xmm2        /* xmm2 = alpha */
    mulsd %xmm2, %xmm4            /* xmm4 = alpha * (A*x)[i] */
    addsd (%r13, %r10, 8), %xmm4  /* xmm4 += w[i] */
    movsd %xmm4, (%r13, %r10, 8)  /* w[i] = result */
    
    inc %r10
    jmp .L_step3_i
.L_step3_done:
    
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
