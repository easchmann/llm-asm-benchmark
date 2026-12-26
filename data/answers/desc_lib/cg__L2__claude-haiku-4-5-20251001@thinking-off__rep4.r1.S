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
    
    # Compute n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)
    
    # Setup pointers: r=work, p=work+n*8, Ap=work+2*n*8
    mov %r11, -16(%rbp)
    mov %rax, %rcx
    shl $3, %rcx
    add %r11, %rcx
    mov %rcx, -24(%rbp)
    shl $1, %rax
    shl $3, %rax
    add %r11, %rax
    mov %rax, -32(%rbp)
    
    # Compute A*x into Ap as temp
    mov -32(%rbp), %rdi
    mov %r10, %rsi
    call compute_Ax
    
    # r = b - Ax
    mov -8(%rbp), %rcx
    xor %rax, %rax
.init_r:
    cmp %rcx, %rax
    jge .init_r_done
    movsd (%rbx, %rax, 8), %xmm0
    mov -32(%rbp), %r8
    subsd (%r8, %rax, 8), %xmm0
    mov -16(%rbp), %r8
    movsd %xmm0, (%r8, %rax, 8)
    inc %rax
    jmp .init_r
.init_r_done:
    
    # p = r
    mov -8(%rbp), %rcx
    xor %rax, %rax
.init_p:
    cmp %rcx, %rax
    jge .init_p_done
    mov -16(%rbp), %r8
    mov -24(%rbp), %r9
    movsd (%r8, %rax, 8), %xmm0
    movsd %xmm0, (%r9, %rax, 8)
    inc %rax
    jmp .init_p
.init_p_done:
    
    xor %rcx, %rcx
.cgloop:
    cmp %r15, %rcx
    jge .cgdone
    
    # r_dot_r
    mov -16(%rbp), %rdi
    mov -8(%rbp), %rsi
    call dotp_self
    movsd %xmm0, -40(%rbp)
    
    # Ap = A*p
    mov -32(%rbp), %rdi
    mov -24(%rbp), %rsi
    call compute_Ax
    
    # p_dot_Ap
    mov -24(%rbp), %rdi
    mov -32(%rbp), %rsi
    mov -8(%rbp), %rdx
    call dotp_two
    movsd %xmm0, -48(%rbp)
    
    # alpha = r_dot_r / p_dot_Ap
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
    movsd -56(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    mov -16(%rbp), %rdi
    mov -32(%rbp), %rsi
    mov -8(%rbp), %rdx
    movsd %xmm1, %xmm0
    call axpy
    
    # new r_dot_r
    mov -16(%rbp), %rdi
    mov -8(%rbp), %rsi
    call dotp_self
    movsd %xmm0, -64(%rbp)
    
    # beta = new_r_dot_r / r_dot_r
    movsd -64(%rbp), %xmm0
    divsd -40(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)
    
    # p = r + beta*p
    mov -24(%rbp), %rdi
    mov -16(%rbp), %rsi
    mov -8(%rbp), %rdx
    movsd -72(%rbp), %xmm0
    call updp
    
    inc %rcx
    jmp .cgloop
    
.cgdone:
    mov -16(%rbp), %rdi
    mov -8(%rbp), %rsi
    call dotp_self
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

dotp_self:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.lp:
    cmp %rsi, %rax
    jge .ep
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .lp
.ep:
    ret

dotp_two:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.lp2:
    cmp %rdx, %rax
    jge .ep2
    movsd (%rdi, %rax, 8), %xmm1
    mulsd (%rsi, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .lp2
.ep2:
    ret

axpy:
    xor %rax, %rax
.lpa:
    cmp %rdx, %rax
    jge .epa
    movsd (%rdi, %rax, 8), %xmm1
    movsd (%rsi, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%rdi, %rax, 8)
    inc %rax
    jmp .lpa
.epa:
    ret

updp:
    xor %rax, %rax
.lpu:
    cmp %rdx, %rax
    jge .epu
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi, %rax, 8), %xmm1
    movsd %xmm1, (%rdi, %rax, 8)
    inc %rax
    jmp .lpu
.epu:
    ret

compute_Ax:
    push %rbx
    push %r8
    push %r9
    mov -8(%rbp), %rbx
    xor %rcx, %rcx
.cax_loop:
    cmp %rbx, %rcx
    jge .cax_end
    
    # Convert linear index to (i,j,k)
    mov %rcx, %rax
    mov %r13, %rdx
    imul %r14, %rdx
    xor %rdx, %rdx
    mov %rcx, %rax
    mov %r13, %r8
    imul %r14, %r8
    div %r8
    mov %rax, %r8  # i
    mov %rdx, %rax # (rcx mod (ny*nz))
    
    xor %rdx, %rdx
    mov %r14, %r9
    div %r9
    mov %rax, %r9  # j
    mov %rdx, %r10 # k
    
    # Load diagonal value * 6
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rsi, %rax, 8), %xmm0
    mulsd six(%rip), %xmm0
    
    # Subtract neighbors (checking bounds)
    cmp $0, %r8
    je .cax_skip_im
    mov %r8, %rax
    dec %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.cax_skip_im:
    
    mov %r8, %rax
    inc %rax
    cmp %r12, %rax
    jge .cax_skip_ip
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.cax_skip_ip:
    
    cmp $0, %r9
    je .cax_skip_jm
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %rdx
    dec %rdx
    add %rdx, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.cax_skip_jm:
    
    mov %r9, %rax
    inc %rax
    cmp %r13, %rax
    jge .cax_skip_jp
    mov %r8, %rdx
    imul %r13, %rdx
    add %rax, %rdx
    imul %r14, %rdx
    add %r10, %rdx
    movsd (%rsi, %rdx, 8), %xmm1
    subsd %xmm1, %xmm0
.cax_skip_jp:
    
    cmp $0, %r10
    je .cax_skip_km
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    mov %r10, %rdx
    dec %rdx
    add %rdx, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.cax_skip_km:
    
    mov %r10, %rax
    inc %rax
    cmp %r14, %rax
    jge .cax_skip_kp
    mov %r8, %rdx
    imul %r13, %rdx
    add %r9, %rdx
    imul %r14, %rdx
    add %rax, %rdx
    movsd (%rsi, %rdx, 8), %xmm1
    subsd %xmm1, %xmm0
.cax_skip_kp:
    
    movsd %xmm0, (%rdi, %rcx, 8)
    inc %rcx
    jmp .cax_loop
    
.cax_end:
    pop %r9
    pop %r8
    pop %rbx
    ret

.data
.align 8
six: .double 6.0
