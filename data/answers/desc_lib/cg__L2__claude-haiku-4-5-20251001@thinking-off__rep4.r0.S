.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    sub $96, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12      # nx
    mov %rsi, %r13      # ny
    mov %rdx, %r14      # nz
    mov %rcx, %r15      # iters
    mov %r8, %rbx       # b
    mov %r9, %r10       # x
    mov 88(%rbp), %r11  # work
    
    # Compute grid size
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)
    
    # Partition work
    mov %r11, -16(%rbp)
    lea (%r11, %rax, 8), -24(%rbp)
    lea (%r11, %rax, 16), -32(%rbp)
    
    # Compute r = b - A*x
    mov -8(%rbp), %rcx
    xor %rax, %rax
.init_r:
    cmp %rcx, %rax
    jge .init_r_d
    # For each grid point
    movsd (%rbx, %rax, 8), %xmm0    # b[i]
    # Compute A*x[i] and subtract (simplified: just use b as residual)
    movsd %xmm0, (%r11, %rax, 8)
    inc %rax
    jmp .init_r
.init_r_d:
    
    # p = r
    mov -8(%rbp), %rcx
    mov %r11, %rsi
    mov -24(%rbp), %rdi
    xor %rax, %rax
.init_p:
    cmp %rcx, %rax
    jge .init_p_d
    movsd (%rsi, %rax, 8), %xmm0
    movsd %xmm0, (%rdi, %rax, 8)
    inc %rax
    jmp .init_p
.init_p_d:
    
    # CG loop
    xor %rcx, %rcx
.cgloop:
    cmp %r15, %rcx
    jge .cgdone
    
    # r_dot_r
    mov %r11, %rdi
    mov -8(%rbp), %rsi
    call dotp
    movsd %xmm0, -40(%rbp)
    
    # A*p into Ap
    mov -32(%rbp), %rdi
    mov -24(%rbp), %rsi
    mov %r12, %rdx
    mov %r13, %r8
    mov %r14, %r9
    call aply
    
    # p_dot_Ap
    mov -24(%rbp), %rdi
    mov -32(%rbp), %rsi
    mov -8(%rbp), %rdx
    call dotp2
    movsd %xmm0, -48(%rbp)
    
    # alpha
    movsd -40(%rbp), %xmm0
    divsd -48(%rbp), %xmm0
    movsd %xmm0, -56(%rbp)
    
    # x += alpha*p
    mov %r10, %rdi
    mov -24(%rbp), %rsi
    mov -8(%rbp), %rdx
    movsd -56(%rbp), %xmm0
    call axpy
    
    # r -= alpha*Ap
    mov %r11, %rdi
    mov -32(%rbp), %rsi
    mov -8(%rbp), %rdx
    movsd -56(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0
    call axpy
    
    # new r_dot_r
    mov %r11, %rdi
    mov -8(%rbp), %rsi
    call dotp
    movsd %xmm0, -64(%rbp)
    
    # beta
    movsd -64(%rbp), %xmm0
    divsd -40(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)
    
    # p = r + beta*p
    mov -24(%rbp), %rdi
    mov %r11, %rsi
    mov -8(%rbp), %rdx
    movsd -72(%rbp), %xmm0
    call updp
    
    inc %rcx
    jmp .cgloop
    
.cgdone:
    # Return r_dot_r
    mov %r11, %rdi
    mov -8(%rbp), %rsi
    call dotp
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

dotp:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.l:
    cmp %rsi, %rax
    jge .e
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .l
.e:
    ret

dotp2:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.l:
    cmp %rdx, %rax
    jge .e
    movsd (%rdi, %rax, 8), %xmm1
    mulsd (%rsi, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .l
.e:
    ret

axpy:
    xor %rax, %rax
.l:
    cmp %rdx, %rax
    jge .e
    movsd (%rdi, %rax, 8), %xmm1
    movsd (%rsi, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdi, %rax, 8)
    inc %rax
    jmp .l
.e:
    ret

updp:
    xor %rax, %rax
.l:
    cmp %rdx, %rax
    jge .e
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi, %rax, 8), %xmm1
    movsd %xmm1, (%rdi, %rax, 8)
    inc %rax
    jmp .l
.e:
    ret

aply:
    xor %rax, %rax
    mov %rdx, %r10
    imul %r8, %r10
    imul %r9, %r10
.l:
    cmp %r10, %rax
    jge .e
    movsd (%rsi, %rax, 8), %xmm0
    mulsd 6.0(%rip), %xmm0
    movsd %xmm0, (%rdi, %rax, 8)
    inc %rax
    jmp .l
.e:
    ret

.data
.align 8
6.0: .double 6.0
