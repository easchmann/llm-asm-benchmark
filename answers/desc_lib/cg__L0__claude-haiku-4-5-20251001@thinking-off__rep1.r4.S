.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    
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
    mov %r10, 40(%rsp)        # save q for apply_internal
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
    mov %r10, 40(%rsp)        # save q for apply_internal
    mov %r11, 48(%rsp)        # save loop counter
    call apply_internal
    mov 48(%rsp), %r11        # restore loop counter
    mov 40(%rsp), %r10        # restore q
    
    # dot(p, q)
    mov %r9, %rsi
    mov 8(%rsp), %rdx
    call dot_product_pq
    movsd %xmm0, 56(%rsp)     # save dot(p,q)
    
    # alpha = rr / dot
    movsd 0(%rsp), %xmm1
    movsd 56(%rsp), %xmm0
    divsd %xmm0, %xmm1
    movsd %xmm1, 44(%rsp)     # alpha
    
    # update x, r
    mov 8(%rsp), %rax
    xor %rbx, %rbx
    mov 24(%rsp), %rcx
    
.L_upd:
    cmp %rax, %rbx
    je .L_upd_end
    movsd 44(%rsp), %xmm0     # alpha
    movsd (%r9,%rbx,8), %xmm1 # p[i]
    mulsd %xmm1, %xmm0
    addsd (%rcx,%rbx,8), %xmm0
    movsd %xmm0, (%rcx,%rbx,8) # x[i] += alpha * p[i]
    
    movsd 44(%rsp), %xmm0     # alpha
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
    movsd %xmm0, 56(%rsp)     # rr_new
    
    # beta = rr_new / rr
    movsd 56(%rsp), %xmm0
    movsd 0(%rsp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, 44(%rsp)     # beta
    
    # rr = rr_new
    movsd 56(%rsp), %xmm0
    movsd %xmm0, 0(%rsp)
    
    # p = r + beta * p
    mov 8(%rsp), %rax
    xor %rbx, %rbx
    
.L_pbeta:
    cmp %rax, %rbx
    je .L_pbeta_end
    movsd 44(%rsp), %xmm0     # beta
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
    add $64, %rsp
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
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    movsd six_const(%rip), %xmm2
    mov %rdi, %r11            # nx
    mov %rsi, %r12            # ny
    mov %rdx, %r13            # nz
    mov %rcx, %r14            # u (input)
    mov 40(%rsp), %r15        # v (output)
    
    xor %r8, %r8              # i = 0
    
.L_ai_i:
    cmp %r11, %r8
    je .L_ai_end
    xor %r9, %r9              # j = 0
    
.L_ai_j:
    cmp %r12, %r9
    je .L_ai_j_end
    xor %r10, %r10            # k = 0
    
.L_ai_k:
    cmp %r13, %r10
    je .L_ai_k_end
    
    # c = (i * ny + j) * nz + k
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    imul %r13, %rax
    add %r10, %rax
    
    # s = 6.0 * u[c]
    movsd (%r14,%rax,8), %xmm0
    mulsd %xmm2, %xmm0
    
    # if (i > 0) s -= u[c - ny*nz]
    cmp $0, %r8
    je .L_ai_ni
    mov %r12, %rbx
    imul %r13, %rbx
    mov %rax, %rcx
    sub %rbx, %rcx
    subsd (%r14,%rcx,8), %xmm0
    
.L_ai_ni:
    # if (i < nx-1) s -= u[c + ny*nz]
    mov %r8, %rbx
    inc %rbx
    cmp %r11, %rbx
    je .L_ai_pi
    mov %r12, %rbx
    imul %r13, %rbx
    mov %rax, %rcx
    add %rbx, %rcx
    subsd (%r14,%rcx,8), %xmm0
    
.L_ai_pi:
    # if (j > 0) s -= u[c - nz]
    cmp $0, %r9
    je .L_ai_nj
    mov %rax, %rcx
    sub %r13, %rcx
    subsd (%r14,%rcx,8), %xmm0
    
.L_ai_nj:
    # if (j < ny-1) s -= u[c + nz]
    mov %r9, %rbx
    inc %rbx
    cmp %r12, %rbx
    je .L_ai_pj
    mov %rax, %rcx
    add %r13, %rcx
    subsd (%r14,%rcx,8), %xmm0
    
.L_ai_pj:
    # if (k > 0) s -= u[c - 1]
    cmp $0, %r10
    je .L_ai_nk
    mov %rax, %rcx
    dec %rcx
    subsd (%r14,%rcx,8), %xmm0
    
.L_ai_nk:
    # if (k < nz-1) s -= u[c + 1]
    mov %r10, %rbx
    inc %rbx
    cmp %r13, %rbx
    je .L_ai_pk
    mov %rax, %rcx
    inc %rcx
    subsd (%r14,%rcx,8), %xmm0
    
.L_ai_pk:
    # v[c] = s
    movsd %xmm0, (%r15,%rax,8)
    
    inc %r10
    jmp .L_ai_k
    
.L_ai_k_end:
    inc %r9
    jmp .L_ai_j
    
.L_ai_j_end:
    inc %r8
    jmp .L_ai_i
    
.L_ai_end:
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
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

.data
.align 8
six_const: .double 6.0
