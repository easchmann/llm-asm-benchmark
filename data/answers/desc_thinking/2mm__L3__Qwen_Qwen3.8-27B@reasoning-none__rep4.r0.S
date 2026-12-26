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
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r13   /* r13=ni */
    mov %rsi, %r14   /* r14=nj */
    mov %rdx, %r15   /* r15=nk */
    mov %rcx, %rbx   /* rbx=nl */
    mov %r8, %r12    /* r12=tmp */
    /* r9=A, r10=B, r11=C */
    
    /* D at rbp+56 (rbp+8 ret + 48 for 5 pushes) */
    /* Actually: rbp is after first push. Then 5 more pushes. 
       [rbp+8] = ret addr
       [rbp+16] = D
       Then 5 pushes = 40 bytes, so D is at rbp+16+40 = rbp+56 */
    mov 56(%rbp), %r8   /* r8=D */
    
    /* Phase 1: tmp = alpha*(A*B) */
    mov $0, %rax
.L1_i:
    cmp %r13, %rax
    jge .L1_done
    mov $0, %rcx
.L1_j:
    cmp %r14, %rcx
    jge .L1_jend
    xorpd %xmm2, %xmm2
    mov $0, %rdx
.L1_k:
    cmp %r15, %rdx
    jge .L1_kend
    /* A[i][k] */
    mov %rax, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    sal $3, %rsi
    movsd 0(%r9,%rsi), %xmm3
    /* B[k][j] */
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
    /* store tmp[i][j] */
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
    mov $0, %rax
.L2_i:
    cmp %r13, %rax
    jge .L2_done
    mov $0, %rdx
.L2_l:
    cmp %rbx, %rdx
    jge .L2_lend
    /* D[i][l] * beta */
    mov %rax, %rsi
    imul %rbx, %rsi
    add %rdx, %rsi
    sal $3, %rsi
    movsd 0(%r8,%rsi), %xmm2
    mulsd %xmm1, %xmm2
    mov $0, %rcx
.L2_j:
    cmp %r14, %rcx
    jge .L2_jend
    /* tmp[i][j] */
    mov %rax, %rsi
    imul %r14, %rsi
    add %rcx, %rsi
    sal $3, %rsi
    movsd 0(%r12,%rsi), %xmm3
    /* C[j][l] */
    mov %rcx, %rsi
    imul %rbx, %rsi
    add %rdx, %rsi
    sal $3, %rsi
    movsd 0(%r11,%rsi), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    inc %rcx
    jmp .L2_j
.L2_jend:
    /* store D[i][l] */
    mov %rax, %rsi
    imul %rbx, %rsi
    add %rdx, %rsi
    sal $3, %rsi
    movsd %xmm2, 0(%r8,%rsi)
    inc %rdx
    jmp .L2_l
.L2_lend:
    inc %rax
    jmp .L2_i
.L2_done:
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
