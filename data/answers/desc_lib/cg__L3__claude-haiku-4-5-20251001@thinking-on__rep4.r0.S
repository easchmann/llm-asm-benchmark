.section .text
.globl cg

cg:
    mov 8(%rsp), %r10
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %r8, %rbx
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, %r11
    
    mov %r10, %r8
    lea (%r10, %r11, 8), %rcx
    lea (%r10, %r11, 16), %rdx
    
    sub $32, %rsp
    
    xorpd %xmm7, %xmm7
    xor %rsi, %rsi
    
.L_init_loop:
    cmp %r11, %rsi
    jge .L_main_loop
    
    mov %rsi, %rax
    xor %rdx, %rdx
    mov %r14, %rcx
    div %rcx
    mov %rax, %r10
    mov %rdx, %rax
    
    xor %rdx, %rdx
    mov %r13, %rcx
    div %rcx
    
    movsd (%r9, %rsi, 8), %xmm0
    movapd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    addsd %xmm0, %xmm1
    addsd %xmm1, %xmm1
    
    test %rdx, %rdx
    jz .L_skip_jm
    mov %rdx, %rcx
    dec %rcx
    mov %r10, %r11_tmp
    imul %r13, %r11_tmp
    add %rcx, %r11_tmp
    imul %r14, %r11_tmp
    add %rax, %r11_tmp
    subsd (%r9, %r11_tmp, 8), %xmm1
.L_skip_jm:
    
    mov %rdx, %rcx
    inc %rcx
    cmp %r13, %rcx
    jge .L_skip_jp
    mov %r10, %r11_tmp
    imul %r13, %r11_tmp
    add %rcx, %r11_tmp
    imul %r14, %r11_tmp
    add %rax, %r11_tmp
    subsd (%r9, %r11_tmp, 8), %xmm1
.L_skip_jp:
    
    test %rax, %rax
    jz .L_skip_km
    mov %rax, %rcx
    dec %rcx
    mov %r10, %r11_tmp
    imul %r13, %r11_tmp
    add %rdx, %r11_tmp
    imul %r14, %r11_tmp
    add %rcx, %r11_tmp
    subsd (%r9, %r11_tmp, 8), %xmm1
.L_skip_km:
    
    mov %rax, %rcx
    inc %rcx
    cmp %r14, %rcx
    jge .L_skip_kp
    mov %r10, %r11_tmp
    imul %r13, %r11_tmp
    add %rdx, %r11_tmp
    imul %r14, %r11_tmp
    add %rcx, %r11_tmp
    subsd (%r9, %r11_tmp, 8), %xmm1
.L_skip_kp:
    
    test %r10, %r10
    jz .L_skip_im
    mov %r10, %rcx
    dec %rcx
    imul %r13, %rcx
    add %rdx, %rcx
    imul %r14, %rcx
    add %rax, %rcx
    subsd (%r9, %rcx, 8), %xmm1
.L_skip_im:
    
    mov %r10, %rcx
    inc %rcx
    cmp %r12, %rcx
    jge .L_skip_ip
    dec %rcx
    inc %rcx
    imul %r13, %rcx
    add %rdx, %rcx
    imul %r14, %rcx
    add %rax, %rcx
    subsd (%r9, %rcx, 8), %xmm1
.L_skip_ip:
    
    movsd (%rbx, %rsi, 8), %xmm2
    subsd %xmm1, %xmm2
    movsd %xmm2, (%r8, %rsi, 8)
    movsd %xmm2, (%rcx, %rsi, 8)
    mulsd %xmm2, %xmm2
    addsd %xmm2, %xmm7
    
    inc %rsi
    jmp .L_init_loop
    
.L_main_loop:
    test %r15, %r15
    jz .L_done
    
    movsd %xmm7, 24(%rsp)
    
    xorpd %xmm0, %xmm0
    xor %rsi, %rsi
    
.L_dot_loop:
    cmp %r11, %rsi
    jge .L_alpha
    movsd (%rcx, %rsi, 8), %xmm1
    mulsd (%rdx, %rsi, 8), %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .L_dot_loop
    
.L_alpha:
    movsd 24(%rsp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, 16(%rsp)
    
    xor %rsi, %rsi
.L_upd_x:
    cmp %r11, %rsi
    jge .L_upd_r
    movsd 16(%rsp), %xmm0
    movsd (%rcx, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r9, %rsi, 8), %xmm1
    movsd %xmm1, (%r9, %rsi, 8)
    inc %rsi
    jmp .L_upd_x
    
.L_upd_r:
    xor %rsi, %rsi
.L_upd_r_loop:
    cmp %r11, %rsi
    jge .L_upd_p
    movsd 16(%rsp), %xmm0
    movsd (%rdx, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    subsd %xmm1, (%r8, %rsi, 8)
    inc %rsi
    jmp .L_upd_r_loop
    
.L_upd_p:
    xorpd %xmm7, %xmm7
    xor %rsi, %rsi
.L_rr_new:
    cmp %r11, %rsi
    jge .L_beta
    movsd (%r8, %rsi, 8), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm7
    inc %rsi
    jmp .L_rr_new
    
.L_beta:
    movsd 24(%rsp), %xmm1
    movsd %xmm7, %xmm0
    divsd %xmm1, %xmm0
    movsd %xmm0, 8(%rsp)
    
    xor %rsi, %rsi
.L_upd_p_loop:
    cmp %r11, %rsi
    jge .L_next_iter
    movsd 8(%rsp), %xmm0
    movsd (%rcx, %rsi, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%r8, %rsi, 8), %xmm1
    movsd %xmm1, (%rcx, %rsi, 8)
    inc %rsi
    jmp .L_upd_p_loop
    
.L_next_iter:
    movsd %xmm7, %xmm7
    dec %r15
    jmp .L_main_loop
    
.L_done:
    add $32, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
