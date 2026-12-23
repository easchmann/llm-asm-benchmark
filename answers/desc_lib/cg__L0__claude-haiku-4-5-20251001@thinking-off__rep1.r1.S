.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $56, %rsp
    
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
    mov %rax, 8(%rsp)         # n
    
    mov 32(%rsp), %r8         # work (r)
    mov %rax, %rcx
    shl $3, %rcx              # n * 8
    mov %r8, %r9
    add %rcx, %r9             # p = work + n
    mov %r9, %r10
    add %rcx, %r10            # q = work + 2*n
    
    # apply(nx, ny, nz, x, q)
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov 24(%rsp), %rcx
    mov %r10, %r11
    call apply_internal
    
    # init r, p
    mov 8(%rsp), %rax
    xor %rbx, %rbx
    mov 16(%rsp), %rcx
    
.L_init:
    cmp %rax, %rbx
    je .L_init_end
    movsd (%rcx,%rbx,8), %xmm0
    subsd (%r10,%rbx,8), %xmm0
    movsd %xmm0, (%r8,%rbx,8)
    movsd %xmm0, (%r9,%rbx,8)
    inc %rbx
    jmp .L_init
    
.L_init_end:
    # rr = dot(r, r)
    mov %r8, %rsi
    mov 8(%rsp), %rdx
    call dot_product
    movsd %xmm0, 0(%rsp)
    
    xor %r11, %r11            # it = 0
    
.L_iter:
    cmp %r15, %r11
    je .L_iter_end
    
    # apply p -> q
    mov %r12, %rdi
    mov %r13, %rsi
    mov %r14, %rdx
    mov %r9, %rcx
    mov %r10, %r11
    push %r11
    mov %r11, %r11_saved(%rsp)
    pop %r11
    
    # Need to save r11 (loop counter)
    mov 8(%rsp), %rax
    mov %r11, 40(%rsp)        # save loop counter
    mov %r10, %r11            # q destination
    call apply_internal
    mov 40(%rsp), %r11        # restore loop counter
    
    # dot(p, q)
    mov %r9, %rsi
    mov 8(%rsp), %rdx
    call dot_product_pq
    movsd %xmm0, 48(%rsp)     # save dot(p,q)
    
    # alpha = rr / dot
    movsd 0(%rsp), %xmm1
    movsd 48(%rsp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, 40(%rsp)     # alpha
    
    # update x, r
    mov 8(%rsp), %rax
    xor %rbx, %rbx
    mov 24(%rsp), %rcx
    
.L_upd:
    cmp %rax, %rbx
    je .L_upd_end
    movsd 40(%rsp), %xmm0     # alpha
    movsd (%r9,%rbx,8), %xmm1 # p[i]
    mulsd %xmm1, %xmm0
    addsd (%rcx,%rbx,8), %xmm0
    movsd %xmm0, (%rcx,%rbx,8) # x[i] += alpha * p[i]
    
    movsd 40(%rsp), %xmm0     # alpha
    movsd (%r10,%rbx,8), %xmm1 # q[i]
    mulsd %xmm1, %xmm0
    movsd (%r8,%rbx,8), %xmm1 # r[i]
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r8,%rbx,8) # r[i] -= alpha * q[i]
    inc %rbx
    jmp .L_upd
    
.L_upd_end:
    # rr_new = dot(r, r)
    mov %r8, %rsi
    mov 8(%rsp), %rdx
    call dot_product
    movsd %xmm0, 48(%rsp)     # rr_new
    
    # beta = rr_new / rr
    movsd 48(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 40(%rsp)     # beta
    
    # rr = rr_new
    movsd 48(%rsp), %xmm0
    movsd %xmm0, 0(%rsp)
    
    # p = r + beta * p
    mov 8(%rsp), %rax
    xor %rbx, %rbx
    
.L_pbeta:
    cmp %rax, %rbx
    je .L_pbeta_end
    movsd 40(%rsp), %xmm0     # beta
    movsd (%r9,%rbx,8), %xmm1 # p[i]
    mulsd %xmm1, %xmm0
    addsd (%r8,%rbx,8), %xmm0 # r[i]
    movsd %xmm0, (%r9,%rbx,8) # p[i] = r[i] + beta * p[i]
    inc %rbx
    jmp .L_pbeta
    
.L_pbeta_end:
    inc %r11
    jmp .L_iter
    
.L_iter_end:
    movsd 0(%rsp), %xmm0
    add $56, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

apply_internal:
    push %rbx
    push %r11
    xor %r11, %r11
    
.L_ai_i:
    cmp %rdi, %r11
    je .L_ai_end
    xor %r10, %r10
    
.L_ai_j:
    cmp %rsi, %r10
    je .L_ai_j_end
    xor %r9, %r9
    
.L_ai_k:
    cmp %rdx, %r9
    je .L_ai_k_end
    
    mov %r11, %rax
    imul %rsi, %rax
    add %r10, %rax
    imul %rdx, %rax
    add %r9, %rax
    
    movsd (%rcx,%rax,8), %xmm0
    movsd %xmm0, %xmm1
    addsd %xmm1, %xmm0
    addsd %xmm0, %xmm0
    addsd %xmm0, %xmm0
    
    cmp $0, %r11
    je .L_ai_ni
    mov %rax, %rbx
    sub %rsi, %rbx
    imul %rdx, %rbx
    subsd (%rcx,%rbx,8), %xmm0
    
.L_ai_ni:
    mov %r11, %rbx
    inc %rbx
    cmp %rdi, %rbx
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
    cmp %rsi, %rbx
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
    cmp %rdx, %rbx
    je .L_ai_pk
    mov %rax, %rbx
    inc %rbx
    subsd (%rcx,%rbx,8), %xmm0
    
.L_ai_pk:
    movsd %xmm0, (%r11,%rax,8)
    inc %r9
    jmp .L_ai_k
    
.L_ai_k_end:
    inc %r10
    jmp .L_ai_j
    
.L_ai_j_end:
    inc %r11
    jmp .L_ai_i
    
.L_ai_end:
    pop %r11
    pop %rbx
    ret

dot_product:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
    
.L_dot:
    cmp %rdx, %rax
    je .L_dot_end
    movsd (%rsi,%rax,8), %xmm1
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
    cmp %rdx, %rax
    je .L_dotpq_end
    movsd (%rsi,%rax,8), %xmm1
    movsd (%r10,%rax,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_dotpq
    
.L_dotpq_end:
    ret
