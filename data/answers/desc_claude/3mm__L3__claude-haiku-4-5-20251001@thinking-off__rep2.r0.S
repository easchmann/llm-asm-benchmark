/* x86-64 assembly implementation of mm3 function
   Computes: G = (A * B) * (C * D)
   Using E for intermediate A*B and F for intermediate C*D
*/

.global mm3

/* Arguments (System V AMD64 ABI):
   rdi = ni (number of rows in A and G)
   rsi = nj (number of cols in B and rows in C)
   rdx = nk (number of cols in A and rows in B)
   rcx = nl (number of cols in D and G)
   r8  = nm (number of cols in C and rows in D)
   r9  = E (pointer to ni x nj matrix, scratch space)
   [rsp+8] = A (pointer to ni x nk matrix)
   [rsp+16] = B (pointer to nk x nj matrix)
   [rsp+24] = F (pointer to nj x nl matrix, scratch space)
   [rsp+32] = C (pointer to nj x nm matrix)
   [rsp+40] = D (pointer to nm x nl matrix)
   [rsp+48] = G (pointer to ni x nl matrix, output)
*/

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    /* Save arguments */
    mov %rdi, %r12        /* ni */
    mov %rsi, %r13        /* nj */
    mov %rdx, %r14        /* nk */
    mov %rcx, %r15        /* nl */
    mov %r8, %rbx         /* nm */
    mov %r9, %r10         /* E pointer */
    mov 16(%rbp), %r11    /* B pointer */
    mov 24(%rbp), %rax    /* F pointer, save to stack */
    mov %rax, -8(%rbp)
    mov 32(%rbp), %r8     /* C pointer */
    mov 40(%rbp), %r9     /* D pointer */
    mov 48(%rbp), %rax    /* G pointer, save to stack */
    mov %rax, (%rsp)
    mov 8(%rbp), %rax     /* A pointer */
    
    /* First: Compute E = A * B
       A is ni x nk, B is nk x nj, E is ni x nj
    */
    xor %rcx, %rcx        /* i = 0 */
.loop_e_i:
    cmp %r12, %rcx
    jge .done_e
    
    xor %rdx, %rdx        /* j = 0 */
.loop_e_j:
    cmp %r13, %rdx
    jge .next_e_i
    
    /* Compute E[i*nj + j] = sum of A[i*nk + k] * B[k*nj + j] for k=0..nk-1 */
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xor %r8d, %r8d        /* k = 0 */
    
.loop_e_k:
    cmp %r14, %r8
    jge .done_e_k
    
    /* A[i*nk + k] */
    mov %rcx, %rsi
    imul %r14, %rsi
    add %r8, %rsi
    movsd (%rax, %rsi, 8), %xmm1
    
    /* B[k*nj + j] */
    mov %r8, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd (%r11, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .loop_e_k
    
.done_e_k:
    /* Store E[i*nj + j] */
    mov %rcx, %rsi
    imul %r13, %rsi
    add %rdx, %rsi
    movsd %xmm0, (%r10, %rsi, 8)
    
    inc %rdx
    jmp .loop_e_j
    
.next_e_i:
    inc %rcx
    jmp .loop_e_i
    
.done_e:
    /* Second: Compute F = C * D
       C is nj x nm, D is nm x nl, F is nj x nl
    */
    xor %rcx, %rcx        /* i = 0 */
    mov -8(%rbp), %r12    /* F pointer */
    
.loop_f_i:
    cmp %r13, %rcx
    jge .done_f
    
    xor %rdx, %rdx        /* j = 0 */
.loop_f_j:
    cmp %r15, %rdx
    jge .next_f_i
    
    /* Compute F[i*nl + j] = sum of C[i*nm + k] * D[k*nl + j] for k=0..nm-1 */
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xor %r11d, %r11d      /* k = 0 */
    
.loop_f_k:
    cmp %rbx, %r11
    jge .done_f_k
    
    /* C[i*nm + k] */
    mov %rcx, %rsi
    imul %rbx, %rsi
    add %r11, %rsi
    movsd (%r8, %rsi, 8), %xmm1
    
    /* D[k*nl + j] */
    mov %r11, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    movsd (%r9, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r11
    jmp .loop_f_k
    
.done_f_k:
    /* Store F[i*nl + j] */
    mov %rcx, %rsi
    imul %r15, %rsi
    add %rdx, %rsi
    movsd %xmm0, (%r12, %rsi, 8)
    
    inc %rdx
    jmp .loop_f_j
    
.next_f_i:
    inc %rcx
    jmp .loop_f_i
    
.done_f:
    /* Third: Compute G = E * F
       E is ni x nj, F is nj x nl, G is ni x nl
    */
    mov (%rsp), %r14      /* G pointer */
    mov -8(%rbp), %r12    /* F pointer */
    mov 8(%rbp), %rax     /* restore A pointer for E location */
    mov %r10, %r12        /* E pointer was in r10 */
    mov -8(%rbp), %r13    /* F pointer */
    
    xor %rcx, %rcx        /* i = 0 */
.loop_g_i:
    cmp 8(%rbp), %rcx     /* use ni which is in stack */
    mov 16(%rbp), %r11d   /* reload ni */
    cmp %r11, %rcx
    jge .done_g
    
    xor %rdx, %rdx        /* j = 0 */
.loop_g_j:
    mov 24(%rbp), %rax    /* reload nl */
    mov %rax, %r11
    cmp %r11, %rdx
    jge .next_g_i
    
    /* Compute G[i*nl + j] = sum of E[i*nj + k] * F[k*nl + j] for k=0..nj-1 */
    vxorpd %xmm0, %xmm0, %xmm0   /* accumulator = 0 */
    xor %r8d, %r8d        /* k = 0 */
    mov 16(%rbp), %r9     /* nj */
    
.loop_g_k:
    cmp %r9, %r8
    jge .done_g_k
    
    /* E[i*nj + k] */
    mov %rcx, %rsi
    mov 16(%rbp), %rax
    imul %rax, %rsi
    add %r8, %rsi
    movsd (%r10, %rsi, 8), %xmm1
    
    /* F[k*nl + j] */
    mov %r8, %rsi
    mov 24(%rbp), %rax
    imul %rax, %rsi
    add %rdx, %rsi
    movsd (%r13, %rsi, 8), %xmm2
    
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %r8
    jmp .loop_g_k
    
.done_g_k:
    /* Store G[i*nl + j] */
    mov %rcx, %rsi
    mov 24(%rbp), %rax
    imul %rax, %rsi
    add %rdx, %rsi
    movsd %xmm0, (%r14, %rsi, 8)
    
    inc %rdx
    jmp .loop_g_j
    
.next_g_i:
    inc %rcx
    jmp .loop_g_i
    
.done_g:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
