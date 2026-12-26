    .globl mm2
    .text
    .p2align 4

mm2:
    /*
     * Entry:
     * %rdi=ni %rsi=nj %rdx=nk %rcx=nl
     * %xmm0=alpha %xmm1=beta
     * %r8=tmp %r9=A %r10=B %r11=C
     * [rsp+8]=D
     */
    
    /* Save callee-saved registers */
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    push %r12
    
    /* Stack layout after pushes (rsp points to the last pushed r12):
       [rsp+0]  = r12 (second push)
       [rsp+8]  = r15
       [rsp+16] = r14
       [rsp+24] = r13
       [rsp+32] = r12 (first push)
       [rsp+40] = rbx
       [rsp+48] = rbp
       [rsp+56] = return address
       [rsp+64] = D (8th argument)
       [rsp+72] = C (7th argument, but we have r11)
       ...
       
       Wait, let me recount. The function takes 10 arguments:
       1. ni (rdi)
       2. nj (rsi)
       3. nk (rdx)
       4. nl (rcx)
       5. alpha (xmm0)
       6. beta (xmm1)
       7. tmp (r8)
       8. A (r9)
       9. B (r10)
       10. C (r11)
       11. D (memory: [rsp+8] on entry)
       
       So on entry, before any pushes:
       [rsp+0] = return address
       [rsp+8] = D
       
       After pushing rbp:
       [rsp+0] = saved rbp
       [rsp+8] = D
       
       After pushing rbx:
       [rsp+0] = saved rbx
       [rsp+8] = saved rbp
       [rsp+16] = D
       
       After pushing r12:
       [rsp+0] = saved r12
       [rsp+8] = saved rbx
       [rsp+16] = saved rbp
       [rsp+24] = D
       
       After pushing r13:
       [rsp+0] = saved r13
       [rsp+8] = saved r12
       [rsp+16] = saved rbx
       [rsp+24] = saved rbp
       [rsp+32] = D
       
       After pushing r14:
       [rsp+0] = saved r14
       [rsp+8] = saved r13
       [rsp+16] = saved r12
       [rsp+24] = saved rbx
       [rsp+32] = saved rbp
       [rsp+40] = D
       
       After pushing r15:
       [rsp+0] = saved r15
       [rsp+8] = saved r14
       [rsp+16] = saved r13
       [rsp+24] = saved r12
       [rsp+32] = saved rbx
       [rsp+40] = saved rbp
       [rsp+48] = D
       
       After pushing r12 (again):
       [rsp+0] = saved r12
       [rsp+8] = saved r15
       [rsp+16] = saved r14
       [rsp+24] = saved r13
       [rsp+32] = saved r12
       [rsp+40] = saved rbx
       [rsp+48] = saved rbp
       [rsp+56] = D
     */
    
    /* Save sizes and pointers */
    mov %rdi, %r13   /* r13=ni */
    mov %rsi, %r14   /* r14=nj */
    mov %rdx, %r15   /* r15=nk */
    mov %rcx, %r12   /* r12=nl */
    
    /* r9=A, r10=B, r11=C */
    /* D is at [rsp+56] */
    
    mov 56(%rsp), %r8   /* r8=D */
    
    /* Phase 1: tmp = alpha*(A*B) */
    /* For each i in [0, ni), for each j in [0, nj): */
    /*   sum = 0 */
    /*   for each k in [0, nk): sum += A[i][k] * B[k][j] */
    /*   tmp[i][j] = alpha * sum */
    
    xor %rax, %rax      /* i = 0 */
.L1_i:
    cmp %r13, %rax
    jge .L1_done
    xor %rcx, %rcx      /* j = 0 */
.L1_j:
    cmp %r14, %rcx
    jge .L1_jend
    xorpd %xmm2, %xmm2  /* sum = 0 */
    xor %rdx, %rdx      /* k = 0 */
.L1_k:
    cmp %r15, %rdx
    jge .L1_kend
    /* A[i][k]: index = i*nk + k, byte offset = (i*nk + k) * 8 */
    mov %rax, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    sal $3, %rsi
    movsd 0(%r9,%rsi), %xmm3
    
    /* B[k][j]: index = k*nj + j, byte offset = (k*nj + j) * 8 */
    mov %rdx, %rsi
    imul %r14, %rsi
    add %rcx, %rsi
    sal $3, %rsi
    movsd 0(%r10,%rsi), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    inc %rdx
    jmp .L1_k
.L1_kend:
    mulsd %xmm0, %xmm2
    /* Store tmp[i][j]: index = i*nj + j */
    mov %rax, %rsi
    imul %r14, %rsi
    add %rcx, %rsi
    sal $3, %rsi
    movsd %xmm2, 0(%r12,%rsi)
    inc %rcx
    jmp .L1_j
.L1_jend:
    inc %rax
    jmp .L1_i
.L1_done:
    
    /* Phase 2: D = beta*D + tmp*C */
    /* For each i in [0, ni), for each l in [0, nl): */
    /*   sum = beta * D[i][l] */
    /*   for each j in [0, nj): sum += tmp[i][j] * C[j][l] */
    /*   D[i][l] = sum */
    
    xor %rax, %rax      /* i = 0 */
.L2_i:
    cmp %r13, %rax
    jge .L2_done
    xor %rdx, %rdx      /* l = 0 */
.L2_l:
    cmp %r12, %rdx
    jge .L2_lend
    /* D[i][l] * beta */
    mov %rax, %rsi
    imul %r12, %rsi
    add %rdx, %rsi
    sal $3, %rsi
    movsd 0(%r8,%rsi), %xmm2
    mulsd %xmm1, %xmm2
    
    xor %rcx, %rcx      /* j = 0 */
.L2_j:
    cmp %r14, %rcx
    jge .L2_jend
    /* tmp[i][j]: index = i*nj + j */
    mov %rax, %rsi
    imul %r14, %rsi
    add %rcx, %rsi
    sal $3, %rsi
    movsd 0(%r12,%rsi), %xmm3
    
    /* C[j][l]: index = j*nl + l */
    mov %rcx, %rsi
    imul %r12, %rsi
    add %rdx, %rsi
    sal $3, %rsi
    movsd 0(%r11,%rsi), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    inc %rcx
    jmp .L2_j
.L2_jend:
    /* Store D[i][l] */
    mov %rax, %rsi
    imul %r12, %rsi
    add %rdx, %rsi
    sal $3, %rsi
    movsd %xmm2, 0(%r8,%rsi)
    inc %rdx
    jmp .L2_l
.L2_lend:
    inc %rax
    jmp .L2_i
.L2_done:
    
    /* Restore callee-saved registers */
    pop %r12
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
