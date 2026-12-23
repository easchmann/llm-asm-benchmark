/*
 * heat3d: 3D heat equation solver
 * rdi = tsteps (number of iterations)
 * rsi = n (array dimension)
 * rdx = A (pointer to first array)
 * rcx = B (pointer to second array)
 */
.globl heat3d
.type heat3d, @function
heat3d:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12       /* r12 = tsteps */
    mov %rsi, %r13       /* r13 = n */
    mov %rdx, %r14       /* r14 = A */
    mov %rcx, %r15       /* r15 = B */
    
    /* Precompute n*n for indexing */
    mov %r13, %rax
    imul %r13, %rax      /* rax = n*n */
    mov %rax, %rbx       /* rbx = n*n */
    
    /* Main time-stepping loop */
    xor %r8, %r8         /* r8 = iteration counter */
    
.loop_time:
    cmp %r12, %r8
    jge .done
    
    /* Determine direction: A->B on even iterations, B->A on odd */
    test %r8, 1
    jz .a_to_b
    
.b_to_a:
    /* Compute A from B */
    mov %r15, %r9        /* r9 = source (B) */
    mov %r14, %r10       /* r10 = dest (A) */
    jmp .compute_step
    
.a_to_b:
    /* Compute B from A */
    mov %r14, %r9        /* r9 = source (A) */
    mov %r15, %r10       /* r10 = dest (B) */
    
.compute_step:
    /* Inner loops: for i=1 to n-2, j=1 to n-2, k=1 to n-2 */
    mov $1, %r11         /* r11 = i */
    
.loop_i:
    cmp %r13, %r11
    jge .next_time_step
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %r11
    jg .next_time_step
    
    mov $1, %r8b         /* r8b = j (use byte register, but compare as needed) */
    
.loop_j:
    movzx %r8b, %rax     /* zero-extend j to 64-bit for comparison */
    cmp %r13, %rax
    jge .next_i
    mov %r13, %rcx
    sub $2, %rcx
    cmp %rcx, %rax
    jg .next_i
    
    mov $1, %rcx         /* rcx = k */
    
.loop_k:
    cmp %r13, %rcx
    jge .next_j
    mov %r13, %rax
    sub $2, %rax
    cmp %rax, %rcx
    jg .next_j
    
    /* Compute index for current element: (i*n + j)*n + k */
    mov %r11, %rax
    imul %r13, %rax      /* rax = i*n */
    movzx %r8b, %rdx
    add %rdx, %rax       /* rax = i*n + j */
    imul %r13, %rax      /* rax = (i*n + j)*n */
    add %rcx, %rax       /* rax = (i*n + j)*n + k */
    
    /* Load source[i,j,k] */
    movsd (%r9,%rax,8), %xmm0
    
    /* Add contributions from neighbors */
    /* i-1 neighbor */
    mov %r11, %rdx
    sub $1, %rdx
    imul %r13, %rdx
    movzx %r8b, %rsi
    add %rsi, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd (%r9,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    
    /* i+1 neighbor */
    mov %r11, %rdx
    add $1, %rdx
    imul %r13, %rdx
    movzx %r8b, %rsi
    add %rsi, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd (%r9,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    
    /* j-1 neighbor */
    mov %r11, %rdx
    imul %r13, %rdx
    movzx %r8b, %rsi
    sub $1, %rsi
    add %rsi, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd (%r9,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    
    /* j+1 neighbor */
    mov %r11, %rdx
    imul %r13, %rdx
    movzx %r8b, %rsi
    add $1, %rsi
    add %rsi, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd (%r9,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    
    /* k-1 neighbor */
    mov %r11, %rdx
    imul %r13, %rdx
    movzx %r8b, %rsi
    add %rsi, %rdx
    imul %r13, %rdx
    mov %rcx, %rsi
    sub $1, %rsi
    add %rsi, %rdx
    movsd (%r9,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    
    /* k+1 neighbor */
    mov %r11, %rdx
    imul %r13, %rdx
    movzx %r8b, %rsi
    add %rsi, %rdx
    imul %r13, %rdx
    mov %rcx, %rsi
    add $1, %rsi
    add %rsi, %rdx
    movsd (%r9,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    
    /* Subtract 6*center */
    mov %r11, %rdx
    imul %r13, %rdx
    movzx %r8b, %rsi
    add %rsi, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd (%r9,%rdx,8), %xmm1
    mulsd .const_6(%rip), %xmm1
    subsd %xmm1, %xmm0
    
    /* Multiply by 0.125 and add center */
    mulsd .const_0125(%rip), %xmm0
    mov %r11, %rdx
    imul %r13, %rdx
    movzx %r8b, %rsi
    add %rsi, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd (%r9,%rdx,8), %xmm1
    addsd %xmm1, %xmm0
    
    /* Store result in destination */
    mov %r11, %rdx
    imul %r13, %rdx
    movzx %r8b, %rsi
    add %rsi, %rdx
    imul %r13, %rdx
    add %rcx, %rdx
    movsd %xmm0, (%r10,%rdx,8)
    
    /* Next k */
    inc %rcx
    jmp .loop_k
    
.next_j:
    inc %r8b
    jmp .loop_j
    
.next_i:
    inc %r11
    jmp .loop_i
    
.next_time_step:
    inc %r8
    jmp .loop_time
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.const_0125:
    .double 0.125
.const_6:
    .double 6.0
