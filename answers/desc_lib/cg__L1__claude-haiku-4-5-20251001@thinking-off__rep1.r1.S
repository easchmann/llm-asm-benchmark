.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $80, %rsp
    
    mov %rdi, %r12        /* nx */
    mov %rsi, %r13        /* ny */
    mov %rdx, %r14        /* nz */
    mov %rcx, %r15        /* iters */
    mov %r8, %r10         /* b */
    mov %r9, %rbx         /* x */
    mov 24(%rbp), %r11    /* work */
    
    /* n = nx*ny*nz */
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -24(%rbp)
    
    /* Setup work pointers */
    mov %r11, %r8         /* r = work */
    lea (%r8, %rax, 8), %r9    /* p = work + n*8 */
    lea (%r9, %rax, 8), %rsi   /* q = work + 2*n*8 */
    
    /* q = A(x) */
    mov %rbx, %rdi
    call .Lapply
    
    /* r = b - q */
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L_r_init:
    cmp %rcx, %rax
    jge .L_r_init_end
    movsd (%r10, %rax, 8), %xmm0
    subsd (%rsi, %rax, 8), %xmm0
    movsd %xmm0, (%r8, %rax, 8)
    inc %rax
    jmp .L_r_init
.L_r_init_end:
    
    /* p = r */
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L_p_init:
    cmp %rcx, %rax
    jge .L_p_init_end
    movsd (%r8, %rax, 8), %xmm0
    movsd %xmm0, (%r9, %rax, 8)
    inc %rax
    jmp .L_p_init
.L_p_init_end:
    
    /* rr = r.r */
    xorpd %xmm0, %xmm0
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L_rr_init:
    cmp %rcx, %rax
    jge .L_rr_init_end
    movsd (%r8, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_rr_init
.L_rr_init_end:
    movsd %xmm0, -32(%rbp)
    
    /* main loop */
    test %r15, %r15
    jle .L_end
    xor %r15, %r15
    
.L_iter:
    cmp -24(%rbp), %r15
    jge .L_end
    
    /* q = A(p) */
    mov %r9, %rdi
    call .Lapply
    
    /* pq = p.q */
    xorpd %xmm0, %xmm0
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L_pq_loop:
    cmp %rcx, %rax
    jge .L_pq_end
    movsd (%r9, %rax, 8), %xmm1
    mulsd (%rsi, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_pq_loop
.L_pq_end:
    
    /* alpha = rr / pq */
    movsd -32(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -40(%rbp)
    
    /* x += alpha*p */
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L_x_loop:
    cmp %rcx, %rax
    jge .L_x_end
    movsd (%rbx, %rax, 8), %xmm0
    movsd (%r9, %rax, 8), %xmm1
    mulsd -40(%rbp), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %rax, 8)
    inc %rax
    jmp .L_x_loop
.L_x_end:
    
    /* r -= alpha*q */
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L_r_loop:
    cmp %rcx, %rax
    jge .L_r_end
    movsd (%r8, %rax, 8), %xmm0
    movsd (%rsi, %rax, 8), %xmm1
    mulsd -40(%rbp), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r8, %rax, 8)
    inc %rax
    jmp .L_r_loop
.L_r_end:
    
    /* rr_new = r.r */
    xorpd %xmm0, %xmm0
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L_rr_new_loop:
    cmp %rcx, %rax
    jge .L_rr_new_end
    movsd (%r8, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_rr_new_loop
.L_rr_new_end:
    
    /* beta = rr_new / rr */
    movsd -32(%rbp), %xmm1
    divsd %xmm1, %xmm0
    
    /* p = r + beta*p */
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L_p_loop:
    cmp %rcx, %rax
    jge .L_p_end
    movsd (%r8, %rax, 8), %xmm1
    movsd (%r9, %rax, 8), %xmm2
    mulsd %xmm0, %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, (%r9, %rax, 8)
    inc %rax
    jmp .L_p_loop
.L_p_end:
    
    /* rr = rr_new (beta now in xmm0 but we need rr_new which wasn't saved) */
    /* Recalculate rr_new */
    xorpd %xmm0, %xmm0
    mov -24(%rbp), %rcx
    xor %rax, %rax
.L_rr_new_calc:
    cmp %rcx, %rax
    jge .L_rr_new_calc_end
    movsd (%r8, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .L_rr_new_calc
.L_rr_new_calc_end:
    movsd %xmm0, -32(%rbp)
    
    inc %r15
    jmp .L_iter
    
.L_end:
    movsd -32(%rbp), %xmm0
    add $80, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.Lapply:
    push %rax
    push %rcx
    push %rdx
    mov %rsi, -8(%rbp)
    xor %rax, %rax
    
.La_loop:
    cmp -24(%rbp), %rax
    jge .La_exit
    
    movsd (%rdi, %rax, 8), %xmm0
    mulsd .LC6(%rip), %xmm0
    
    mov %rax, %rcx
    mov %r13, %rdx
    imul %r14, %rdx
    
    /* i-1 */
    cmp %rdx, %rcx
    jl .La_no_im1
    mov %rcx, %rdx
    sub %rdx, %rcx
    
    mov %r13, %rdx
    imul %r14, %rdx
    mov %rax, %rcx
    sub %rdx, %rcx
    movsd (%rdi, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
.La_no_im1:
    
    /* i+1 */
    mov %r13, %rdx
    imul %r14, %rdx
    mov %rax, %rcx
    add %rdx, %rcx
    cmp -24(%rbp), %rcx
    jge .La_no_ip1
    movsd (%rdi, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
.La_no_ip1:
    
    /* j-1 */
    mov %rax, %rcx
    xor %edx, %edx
    mov %r13, %r10
    imul %r14, %r10
    div %r10
    mov %rcx, %r10
    mov %r10, %rdx
    xor %ecx, %ecx
    mov %r14, %r11
    div %r11
    cmp $0, %rcx
    je .La_no_jm1
    mov %rax, %rcx
    sub %r14, %rcx
    movsd (%rdi, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
.La_no_jm1:
    
    /* j+1 */
    mov %rax, %rcx
    add %r14, %rcx
    cmp -24(%rbp), %rcx
    jge .La_no_jp1
    movsd (%rdi, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
.La_no_jp1:
    
    /* k-1 */
    mov %rax, %rcx
    xor %edx, %edx
    mov %r14, %r10
    div %r10
    cmp $0, %rdx
    je .La_no_km1
    mov %rax, %rcx
    dec %rcx
    movsd (%rdi, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
.La_no_km1:
    
    /* k+1 */
    inc %rdx
    cmp %r14, %rdx
    jge .La_no_kp1
    mov %rax, %rcx
    inc %rcx
    movsd (%rdi, %rcx, 8), %xmm1
    subsd %xmm1, %xmm0
.La_no_kp1:
    
    mov -8(%rbp), %rcx
    movsd %xmm0, (%rcx, %rax, 8)
    
    inc %rax
    jmp .La_loop
    
.La_exit:
    pop %rdx
    pop %rcx
    pop %rax
    ret

.section .rodata
.align 8
.LC6: .double 6.0
