.globl mm2
.type mm2, @function

mm2:
    /* Arguments (System V AMD64 ABI):
       rdi = ni
       rsi = nj
       rdx = nk
       rcx = nl
       xmm0 = alpha (double)
       xmm1 = beta (double)
       r8  = tmp pointer
       r9  = A pointer
       stack at rsp+0 (return addr), rsp+8 = B, rsp+16 = C, rsp+24 = D
    */
    
    push %rbp
    mov %rsp, %rbp
    
    /* Read stack arguments before more pushes */
    mov 16(%rbp), %r10      /* r10 = B pointer */
    mov 24(%rbp), %r11      /* r11 = C pointer */
    mov 32(%rbp), %r12      /* r12 = D pointer */
    
    /* Save callee-saved registers */
    push %rbx
    push %r13
    push %r14
    push %r15
    sub $16, %rsp           /* Space for alpha and beta on stack */
    
    /* Save arguments in callee-saved locations */
    mov %rdi, %r13          /* r13 = ni */
    mov %rsi, %r14          /* r14 = nj */
    mov %rdx, %r15          /* r15 = nk */
    mov %rcx, %rbx          /* rbx = nl */
    movsd %xmm0, -8(%rbp)   /* save alpha on stack */
    movsd %xmm1, -16(%rbp)  /* save beta on stack */
    
    /* r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D (already set above) */
    
    /* First phase: compute tmp = alpha * A * B
       For each (i, j) in tmp: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    */
    
    xor %rcx, %rcx          /* rcx = i counter */
loop_i_tmp:
    cmp %r13, %rcx
    jge phase2_start
    
    xor %rdx, %rdx          /* rdx = j counter */
loop_j_tmp:
    cmp %r14, %rdx
    jge next_i_tmp
    
    /* Compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j]) */
    pxor %xmm2, %xmm2       /* xmm2 = 0 (accumulator) */
    xor %rax, %rax          /* rax = k counter */
    
loop_k_tmp:
    cmp %r15, %rax
    jge end_k_tmp
    
    /* A[i][k] is at offset i*nk + k */
    mov %rcx, %rsi
    imul %r15, %rsi
    add %rax, %rsi
    movsd (%r9, %rsi, 8), %xmm3
    
    /* B[k][j] is at offset k*nj + j */
    mov %rax, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd (%r10, %rsi, 8), %xmm4
    
    mulsd %xmm4, %xmm3      /* xmm3 = A[i][k] * B[k][j] */
    addsd %xmm3, %xmm2      /* accumulate */
    
    inc %rax
    jmp loop_k_tmp
    
end_k_tmp:
    /* Multiply by alpha */
    movsd -8(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    /* Store tmp[i][j] */
    mov %rcx, %rsi
    imul %r14, %rsi
    add %rdx, %rsi
    movsd %xmm2, (%r8, %rsi, 8)
    
    inc %rdx
    jmp loop_j_tmp
    
next_i_tmp:
    inc %rcx
    jmp loop_i_tmp

phase2_start:
    /* Second phase: D = beta * D + tmp * C
       For each (i, j) in D: D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
    */
    
    xor %rcx, %rcx          /* rcx = i counter */
loop_i_d:
    cmp %r13, %rcx
    jge done
    
    xor %rdx, %rdx          /* rdx = j counter */
loop_j_d:
    cmp %rbx, %rdx
    jge next_i_d
    
    /* Compute D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j]) */
    
    /* Load D[i][j] */
    mov %rcx, %rax
    imul %rbx, %rax
    add %rdx, %rax
    movsd (%r12, %rax, 8), %xmm2
    
    /* Multiply by beta */
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    /* Accumulate sum_k(tmp[i][k] * C[k][j]) */
    pxor %xmm3, %xmm3       /* xmm3 = accumulator for product sum */
    xor %rax, %rax          /* rax = k counter */
    
loop_k_d:
    cmp %r14, %rax
    jge end_k_d
    
    /* tmp[i][k] is at offset i*nj + k */
    mov %rcx, %rsi
    imul %r14, %rsi
    add %rax, %rsi
    movsd (%r8, %rsi, 8), %xmm4
    
    /* C[k][j] is at offset k*nl + j */
    mov %rax, %rsi
    imul %rbx, %rsi
    add %rdx, %rsi
    movsd (%r11, %rsi, 8), %xmm5
    
    mulsd %xmm5, %xmm4      /* xmm4 = tmp[i][k] * C[k][j] */
    addsd %xmm4, %xmm3      /* accumulate */
    
    inc %rax
    jmp loop_k_d
    
end_k_d:
    /* Add to beta*D[i][j] */
    addsd %xmm3, %xmm2
    
    /* Store D[i][j] */
    mov %rcx, %rax
    imul %rbx, %rax
    add %rdx, %rax
    movsd %xmm2, (%r12, %rax, 8)
    
    inc %rdx
    jmp loop_j_d
    
next_i_d:
    inc %rcx
    jmp loop_i_d

done:
    add $16, %rsp            /* Clean up local variables */
    pop %r15
    pop %r14
    pop %r13
    pop %rbx
    pop %rbp
    ret
