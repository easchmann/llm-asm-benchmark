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
       rsp+8 (before any pushes) = B pointer
       rsp+16 = C pointer
       rsp+24 = D pointer
    */
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp            /* Space for alpha and beta */
    
    /* Save arguments in callee-saved locations */
    mov %rdi, %r12          /* r12 = ni */
    mov %rsi, %r13          /* r13 = nj */
    mov %rdx, %r14          /* r14 = nk */
    mov %rcx, %r15          /* r15 = nl */
    movsd %xmm0, -8(%rbp)   /* save alpha on stack */
    movsd %xmm1, -16(%rbp)  /* save beta on stack */
    
    mov %r8, %rbx           /* rbx = tmp */
    mov %r9, %r10           /* r10 = A */
    mov 56(%rsp), %r11      /* r11 = B pointer */
    mov 64(%rsp), %rcx      /* rcx = C pointer */
    mov 72(%rsp), %rdx      /* rdx = D pointer */
    
    /* Save C and D pointers in callee-saved registers */
    push %rcx                /* save C on stack at rsp+0 */
    push %rdx                /* save D on stack at rsp+8 */
    
    /* First phase: compute tmp = alpha * A * B
       For each (i, j) in tmp: tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j])
    */
    
    xor %r8, %r8            /* r8 = i counter */
loop_i_tmp:
    cmp %r12, %r8
    jge phase2_start
    
    xor %r9, %r9            /* r9 = j counter */
loop_j_tmp:
    cmp %r13, %r9
    jge next_i_tmp
    
    /* Compute tmp[i][j] = alpha * sum_k(A[i][k] * B[k][j]) */
    pxor %xmm2, %xmm2       /* xmm2 = 0 (accumulator) */
    xor %rax, %rax          /* rax = k counter */
    
loop_k_tmp:
    cmp %r14, %rax
    jge end_k_tmp
    
    /* A[i][k] is at offset i*nk + k */
    mov %r8, %rcx
    imul %r14, %rcx
    add %rax, %rcx
    movsd (%r10, %rcx, 8), %xmm3
    
    /* B[k][j] is at offset k*nj + j */
    mov %rax, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    movsd (%r11, %rcx, 8), %xmm4
    
    mulsd %xmm4, %xmm3      /* xmm3 = A[i][k] * B[k][j] */
    addsd %xmm3, %xmm2      /* accumulate */
    
    inc %rax
    jmp loop_k_tmp
    
end_k_tmp:
    /* Multiply by alpha */
    movsd -8(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    /* Store tmp[i][j] */
    mov %r8, %rcx
    imul %r13, %rcx
    add %r9, %rcx
    movsd %xmm2, (%rbx, %rcx, 8)
    
    inc %r9
    jmp loop_j_tmp
    
next_i_tmp:
    inc %r8
    jmp loop_i_tmp

phase2_start:
    /* Second phase: D = beta * D + tmp * C
       For each (i, j) in D: D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j])
    */
    
    mov 0(%rsp), %rcx       /* rcx = C pointer */
    mov 8(%rsp), %rdx       /* rdx = D pointer */
    
    xor %r8, %r8            /* r8 = i counter */
loop_i_d:
    cmp %r12, %r8
    jge done
    
    xor %r9, %r9            /* r9 = j counter */
loop_j_d:
    cmp %r15, %r9
    jge next_i_d
    
    /* Compute D[i][j] = beta * D[i][j] + sum_k(tmp[i][k] * C[k][j]) */
    
    /* Load D[i][j] */
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    movsd (%rdx, %rax, 8), %xmm2
    
    /* Multiply by beta */
    movsd -16(%rbp), %xmm0
    mulsd %xmm0, %xmm2
    
    /* Accumulate sum_k(tmp[i][k] * C[k][j]) */
    pxor %xmm3, %xmm3       /* xmm3 = accumulator for product sum */
    xor %rax, %rax          /* rax = k counter */
    
loop_k_d:
    cmp %r13, %rax
    jge end_k_d
    
    /* tmp[i][k] is at offset i*nj + k */
    mov %r8, %r10
    imul %r13, %r10
    add %rax, %r10
    movsd (%rbx, %r10, 8), %xmm4
    
    /* C[k][j] is at offset k*nl + j */
    mov %rax, %r10
    imul %r15, %r10
    add %r9, %r10
    movsd (%rcx, %r10, 8), %xmm5
    
    mulsd %xmm5, %xmm4      /* xmm4 = tmp[i][k] * C[k][j] */
    addsd %xmm4, %xmm3      /* accumulate */
    
    inc %rax
    jmp loop_k_d
    
end_k_d:
    /* Add to beta*D[i][j] */
    addsd %xmm3, %xmm2
    
    /* Store D[i][j] */
    mov %r8, %rax
    imul %r15, %rax
    add %r9, %rax
    movsd %xmm2, (%rdx, %rax, 8)
    
    inc %r9
    jmp loop_j_d
    
next_i_d:
    inc %r8
    jmp loop_i_d

done:
    add $32, %rsp            /* Clean up 16 (local) + 16 (saved pointers) */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
