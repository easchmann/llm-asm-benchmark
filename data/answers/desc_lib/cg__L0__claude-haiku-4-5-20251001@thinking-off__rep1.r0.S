.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp
    
    mov %rdi, %r12            # nx
    mov %rsi, %r13            # ny
    mov %rdx, %r14            # nz
    mov %rcx, %r15            # iters
    mov %r8, 16(%rsp)         # b
    mov %r9, 24(%rsp)         # x
    mov 16(%rbp), %rax        # work
    mov %rax, 32(%rsp)
    
    # n = nx * ny * nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, 8(%rsp)
    
    mov 32(%rsp), %r8         # work
    mov %rax, %rcx
    lea (%r8,%rcx,8), %r9
    lea (%r8,%rcx,8,2), %r10
    
    # apply(nx, ny, nz, x, q)
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov 24(%rsp), %rcx
    mov %r10, %r8
    call apply_internal
    
    # init r, p
    mov 8(%rsp), %r11
    xor %rax, %rax
    mov 16(%rsp), %rbx
    
.L_init:
    cmp %rax, %r11
    je .L_init_end
    movsd (%rbx,%rax,8), %xmm0
    subsd (%r10,%rax,8), %xmm0
    movsd %xmm0, (%r8,%rax,8)
    movsd %xmm0, (%r9,%rax,8)
    inc %rax
    jmp .L_init
    
.L_init_end:
    # rr = dot(r, r)
    mov %r8, %rbx
    mov 8(%rsp), %rcx
    call dot_product
    movsd %xmm0, 0(%rsp)
    
    xor %r11, %r11
    
.L_iter:
    cmp %r11, %r15
    je .L_iter_end
    
    # apply p -> q
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov %r9, %rcx
    mov %r10, %r8
    call apply_internal
    
    # dot(p, q)
    mov %r9, %rbx
    mov 8(%rsp), %rcx
    call dot_product_pq
    
    # alpha = rr / dot
    movsd 0(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 0(%rsp)
    
    # update x, r
    mov 8(%rsp), %rcx
    xor %rax, %rax
    mov 24(%rsp), %r11
    
.L_upd:
    cmp %rax, %rcx
    je .L_upd_end
    movsd 0(%rsp), %xmm0
    movsd (%r9,%rax,8), %xmm1
    mulsd %xmm1, %xmm0
    addsd (%r11,%rax,8), %xmm0
    movsd %xmm0, (%r11,%rax,8)
    movsd 0(%rsp), %xmm0
    movsd (%r10,%rax,8), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%r8,%rax,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r8,%rax,8)
    inc %rax
    jmp .L_upd
    
.L_upd_end:
    inc %r11
    jmp .L_iter
    
.L_iter_end:
    movsd 0(%rsp), %xmm0
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

apply_internal:
    push %rbx
    xor %r11, %r11
    
.L_ai_i:
    cmp %r11, %rdi
    je .L_ai_end
    xor %r10, %r10
    
.L_ai_j:
    cmp %r10, %rsi
    je .L_ai_j_end
    xor %r9, %r9
    
.L_ai_k:
    cmp %r9, %rdx
    je .L_ai_k_end
    
    mov %r11, %rax
    imul %rsi, %rax
    add %r10, %rax
    imul %rdx, %rax
    add %r9, %rax
    
    movsd (%rcx,%rax,8), %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm0
    movsd (%rcx,%rax,8), %xmm1
    addsd %xmm1, %xmm0
    addsd %xmm1, %xmm0
    
    cmp $0, %r11
    je .L_ai_ni
    mov %rax, %rbx
    sub %rsi, %rbx
    imul %rdx, %rbx
    subsd (%rcx,%rbx,8), %xmm0
    
.L_ai_ni:
    mov %r11, %rbx
    inc %rbx
    cmp %rbx, %rdi
    je .L_ai_pi
    mov %rax, %rbx
    add %rsi, %rbx
    imul %rdx, %rbx
    subsd (%rcx,%rbx,8), %xmm0
    
.L_ai_pi:
    cmp $0, %r10
    je .L_ai_nj
    mov %rax, %rbx
    sub %rdx, %rbx
    subsd (%rcx,%rbx,8), %xmm0
    
.L_ai_nj:
    mov %r10, %rbx
    inc %rbx
    cmp %rbx, %rsi
    je .L_ai_pj
    mov %rax, %rbx
    add %rdx, %rbx
    subsd (%rcx,%rbx,8), %xmm0
    
.L_ai_pj:
    cmp $0, %r9
    je .L_ai_nk
    mov %rax, %rbx
    dec %rbx
    subsd (%rcx,%rbx,8), %xmm0
    
.L_ai_nk:
    mov %r9, %rbx
    inc %rbx
    cmp %rbx, %rdx
    je .L_ai_pk
    mov %rax, %rbx
    inc %rbx
    subsd (%rcx,%rbx,8), %xmm0
    
.L_ai_pk:
    movsd %xmm0, (%r8,%rax,8)
    inc %r9
    jmp .L_ai_k
    
.L_ai_k_end:
    inc %r10
    jmp .L_ai_j
    
.L_ai_j_end:
    inc %r11
    jmp .L_ai_i
    
.L_ai_end:
    pop %rbx
    ret

dot_product:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    
.L_dot:
    cmp %rax, %rcx
    je .L_dot_end
    movsd (%rbx,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_dot
    
.L_dot_end:
    ret

dot_product_pq:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    
.L_dotpq:
    cmp %rax, %rcx
    je .L_dotpq_end
    movsd (%rbx,%rax,8), %xmm1
    movsd (%r10,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_dotpq
    
.L_dotpq_end:
    ret
