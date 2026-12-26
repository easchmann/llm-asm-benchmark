.globl cg

.section .text
cg:
    push %rbp
    mov %rsp, %rbp
    sub $160, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, rsp+8=work
    mov %rdi, -8(%rbp)
    mov %rsi, -16(%rbp)
    mov %rdx, -24(%rbp)
    mov %rcx, -32(%rbp)
    mov %r8, -40(%rbp)
    mov %r9, -48(%rbp)
    mov 16(%rbp), %r10
    mov %r10, -56(%rbp)
    
    # n = nx*ny*nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, -64(%rbp)
    
    # r, p, Ap pointers in work
    mov -56(%rbp), %r11
    lea (%r11, %rax, 8), %r12
    lea (%r12, %rax, 8), %r13
    mov %r11, -72(%rbp)
    mov %r12, -80(%rbp)
    mov %r13, -88(%rbp)
    
    # r = b - A*x
    mov -8(%rbp), %rdi
    mov -16(%rbp), %rsi
    mov -24(%rbp), %rdx
    mov -40(%rbp), %rcx
    mov -48(%rbp), %r8
    mov -72(%rbp), %r9
    call .compute_r_inline
    
    # p = r
    mov -72(%rbp), %rdi
    mov -80(%rbp), %rsi
    mov -64(%rbp), %rdx
    call .copy_inline
    
    xor %r15, %r15
.loop:
    cmp -32(%rbp), %r15
    jge .end_loop
    
    # rr = r . r
    mov -72(%rbp), %rdi
    mov -64(%rbp), %rsi
    call .dot_inline
    movsd %xmm0, -96(%rbp)
    
    # Ap = A * p
    mov -8(%rbp), %rdi
    mov -16(%rbp), %rsi
    mov -24(%rbp), %rdx
    mov -80(%rbp), %rcx
    mov -88(%rbp), %r8
    call .apply_laplacian_inline
    
    # pAp = p . Ap
    mov -80(%rbp), %rdi
    mov -88(%rbp), %rsi
    mov -64(%rbp), %rdx
    call .dot2_inline
    movsd %xmm0, -104(%rbp)
    
    # alpha = rr / pAp
    movsd -96(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp)
    
    # x += alpha * p
    mov -48(%rbp), %rdi
    mov -80(%rbp), %rsi
    movsd -112(%rbp), %xmm0
    mov -64(%rbp), %rdx
    call .axpy_inline
    
    # r -= alpha * Ap
    mov -72(%rbp), %rdi
    mov -88(%rbp), %rsi
    movsd -112(%rbp), %xmm0
    xorpd %xmm2, %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, %xmm0
    mov -64(%rbp), %rdx
    call .axpy_inline
    
    # new_rr = r . r
    mov -72(%rbp), %rdi
    mov -64(%rbp), %rsi
    call .dot_inline
    movsd %xmm0, -120(%rbp)
    
    # beta = new_rr / rr
    movsd -120(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp)
    
    # p = r + beta * p
    mov -80(%rbp), %rdi
    mov -72(%rbp), %rsi
    mov -64(%rbp), %rdx
    call .copy_inline
    
    mov -80(%rbp), %rdi
    mov -80(%rbp), %rsi
    movsd -128(%rbp), %xmm0
    mov -64(%rbp), %rdx
    call .axpy_inline
    
    inc %r15
    jmp .loop
    
.end_loop:
    # return r . r
    mov -72(%rbp), %rdi
    mov -64(%rbp), %rsi
    call .dot_inline
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $160, %rsp
    pop %rbp
    ret

.dot_inline:
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.d_lp:
    cmp %rsi, %rcx
    jge .d_dn
    movsd (%rdi, %rcx, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .d_lp
.d_dn:
    ret

.dot2_inline:
    xorpd %xmm0, %xmm0
    xor %rcx, %rcx
.d2_lp:
    cmp %rdx, %rcx
    jge .d2_dn
    movsd (%rdi, %rcx, 8), %xmm1
    movsd (%rsi, %rcx, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rcx
    jmp .d2_lp
.d2_dn:
    ret

.copy_inline:
    xor %rcx, %rcx
.c_lp:
    cmp %rdx, %rcx
    jge .c_dn
    movsd (%rsi, %rcx, 8), %xmm0
    movsd %xmm0, (%rdi, %rcx, 8)
    inc %rcx
    jmp .c_lp
.c_dn:
    ret

.axpy_inline:
    xor %rcx, %rcx
.a_lp:
    cmp %rdx, %rcx
    jge .a_dn
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdi, %rcx, 8), %xmm1
    movsd %xmm1, (%rdi, %rcx, 8)
    inc %rcx
    jmp .a_lp
.a_dn:
    ret

.compute_r_inline:
    # rdi=nx, rsi=ny, rdx=nz, rcx=b, r8=x, r9=r
    xor %r10, %r10
.cr_i:
    cmp %rdi, %r10
    jge .cr_end
    xor %r11, %r11
.cr_j:
    cmp %rsi, %r11
    jge .cr_i_next
    xor %r12, %r12
.cr_k:
    cmp %rdx, %r12
    jge .cr_j_next
    
    mov %r10, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    
    movsd (%rcx, %rbx, 8), %xmm0
    movsd (%r8, %rbx, 8), %xmm1
    mulsd .six(%rip), %xmm1
    subsd %xmm1, %xmm0
    
    # Subtract x[i-1,j,k]
    cmp $0, %r10
    je .skip_im
    mov %r10, %rbx
    sub $1, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    subsd (%r8, %rbx, 8), %xmm0
.skip_im:
    
    # Subtract x[i+1,j,k]
    lea 1(%r10), %rbx
    cmp %rdi, %rbx
    jge .skip_ip
    mov %rbx, %r13
    imul %rsi, %r13
    add %r11, %r13
    imul %rdx, %r13
    add %r12, %r13
    subsd (%r8, %r13, 8), %xmm0
.skip_ip:
    
    # Subtract x[i,j-1,k]
    cmp $0, %r11
    je .skip_jm
    mov %r10, %rbx
    imul %rsi, %rbx
    lea -1(%r11), %r13
    add %r13, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    subsd (%r8, %rbx, 8), %xmm0
.skip_jm:
    
    # Subtract x[i,j+1,k]
    lea 1(%r11), %rbx
    cmp %rsi, %rbx
    jge .skip_jp
    mov %r10, %r13
    imul %rsi, %r13
    add %rbx, %r13
    imul %rdx, %r13
    add %r12, %r13
    subsd (%r8, %r13, 8), %xmm0
.skip_jp:
    
    # Subtract x[i,j,k-1]
    cmp $0, %r12
    je .skip_km
    mov %r10, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    lea -1(%r12), %r13
    add %r13, %rbx
    subsd (%r8, %rbx, 8), %xmm0
.skip_km:
    
    # Subtract x[i,j,k+1]
    lea 1(%r12), %rbx
    cmp %rdx, %rbx
    jge .skip_kp
    mov %r10, %r13
    imul %rsi, %r13
    add %r11, %r13
    imul %rdx, %r13
    add %rbx, %r13
    subsd (%r8, %r13, 8), %xmm0
.skip_kp:
    
    mov %r10, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    movsd %xmm0, (%r9, %rbx, 8)
    
    inc %r12
    jmp .cr_k
.cr_j_next:
    inc %r11
    jmp .cr_j
.cr_i_next:
    inc %r10
    jmp .cr_i
.cr_end:
    ret

.apply_laplacian_inline:
    # rdi=nx, rsi=ny, rdx=nz, rcx=p, r8=Ap
    xor %r10, %r10
.al_i:
    cmp %rdi, %r10
    jge .al_end
    xor %r11, %r11
.al_j:
    cmp %rsi, %r11
    jge .al_i_next
    xor %r12, %r12
.al_k:
    cmp %rdx, %r12
    jge .al_j_next
    
    mov %r10, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    
    movsd (%rcx, %rbx, 8), %xmm0
    mulsd .six(%rip), %xmm0
    
    cmp $0, %r10
    je .al_skip_im
    mov %r10, %rbx
    sub $1, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    subsd (%rcx, %rbx, 8), %xmm0
.al_skip_im:
    
    lea 1(%r10), %rbx
    cmp %rdi, %rbx
    jge .al_skip_ip
    mov %rbx, %r13
    imul %rsi, %r13
    add %r11, %r13
    imul %rdx, %r13
    add %r12, %r13
    subsd (%rcx, %r13, 8), %xmm0
.al_skip_ip:
    
    cmp $0, %r11
    je .al_skip_jm
    mov %r10, %rbx
    imul %rsi, %rbx
    lea -1(%r11), %r13
    add %r13, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    subsd (%rcx, %rbx, 8), %xmm0
.al_skip_jm:
    
    lea 1(%r11), %rbx
    cmp %rsi, %rbx
    jge .al_skip_jp
    mov %r10, %r13
    imul %rsi, %r13
    add %rbx, %r13
    imul %rdx, %r13
    add %r12, %r13
    subsd (%rcx, %r13, 8), %xmm0
.al_skip_jp:
    
    cmp $0, %r12
    je .al_skip_km
    mov %r10, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    lea -1(%r12), %r13
    add %r13, %rbx
    subsd (%rcx, %rbx, 8), %xmm0
.al_skip_km:
    
    lea 1(%r12), %rbx
    cmp %rdx, %rbx
    jge .al_skip_kp
    mov %r10, %r13
    imul %rsi, %r13
    add %r11, %r13
    imul %rdx, %r13
    add %rbx, %r13
    subsd (%rcx, %r13, 8), %xmm0
.al_skip_kp:
    
    mov %r10, %rbx
    imul %rsi, %rbx
    add %r11, %rbx
    imul %rdx, %rbx
    add %r12, %rbx
    movsd %xmm0, (%r8, %rbx, 8)
    
    inc %r12
    jmp .al_k
.al_j_next:
    inc %r11
    jmp .al_j
.al_i_next:
    inc %r10
    jmp .al_i
.al_end:
    ret

.section .data
.six:
    .double 6.0
