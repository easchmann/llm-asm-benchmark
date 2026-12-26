.text
.globl cg

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $168, %rsp
    
    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, [rbp+16]=work
    
    # Calculate n = nx*ny*nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r12          # r12 = n
    
    # Save parameters
    mov %rdi, %r13          # r13 = nx
    mov %rsi, %r14          # r14 = ny  
    mov %rdx, %r15          # r15 = nz
    mov %rcx, -104(%rbp)    # save iters on stack
    
    # Save pointers
    mov %r8, -8(%rbp)       # b
    mov %r9, -16(%rbp)      # x
    mov 16(%rbp), %rbx
    mov %rbx, -24(%rbp)     # work
    
    # Set up work array pointers
    mov %rbx, -32(%rbp)     # r = work+0
    lea (%rbx,%r12,8), %rax
    mov %rax, -40(%rbp)     # p = work+n*8
    lea (%rax,%r12,8), %rax
    mov %rax, -48(%rbp)     # Ap = work+2*n*8
    
    # stride_i = ny*nz
    mov %r14, %rax
    imul %r15, %rax
    mov %rax, -56(%rbp)
    
    # Copy b to r
    mov -8(%rbp), %rsi
    mov -32(%rbp), %rdi
    mov %r12, %rcx
.copy_b:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .copy_b
    
    # r -= A*x
    mov -16(%rbp), %r8
    mov -32(%rbp), %r9
    
    xor %rcx, %rcx
.lapl_i:
    cmp %rcx, %r13
    jge .lapl_done
    xor %r11, %r11
.lapl_j:
    cmp %r11, %r14
    jge .lapl_ni
    xor %rbx, %rbx
.lapl_k:
    cmp %rbx, %r15
    jge .lapl_nj
    
    mov %rcx, %rax
    imul %r14, %rax
    add %r11, %rax
    imul %r15, %rax
    add %rbx, %rax
    
    movsd (%r8,%rax,8), %xmm0
    mulsd .const_6(%rip), %xmm0
    movsd %xmm0, %xmm1
    
    cmp $0, %rcx
    je .skip_im1
    mov %rax, %rdx
    sub -56(%rbp), %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_im1:
    
    mov %rcx, %rdx
    inc %rdx
    cmp %rdx, %r13
    jbe .skip_ip1
    mov %rax, %rdx
    add -56(%rbp), %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_ip1:
    
    cmp $0, %r11
    je .skip_jm1
    mov %rax, %rdx
    sub %r15, %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_jm1:
    
    mov %r11, %rdx
    inc %rdx
    cmp %rdx, %r14
    jbe .skip_jp1
    mov %rax, %rdx
    add %r15, %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_jp1:
    
    cmp $0, %rbx
    je .skip_km1
    mov %rax, %rdx
    dec %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_km1:
    
    mov %rbx, %rdx
    inc %rdx
    cmp %rdx, %r15
    jbe .skip_kp1
    mov %rax, %rdx
    inc %rdx
    movsd (%r8,%rdx,8), %xmm0
    subsd %xmm0, %xmm1
.skip_kp1:
    
    movsd (%r9,%rax,8), %xmm0
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    
    inc %rbx
    jmp .lapl_k
.lapl_nj:
    inc %r11
    jmp .lapl_j
.lapl_ni:
    inc %rcx
    jmp .lapl_i
    
.lapl_done:
    # Compute initial r.r
    xorpd %xmm2, %xmm2
    mov -32(%rbp), %rsi
    mov %r12, %rcx
.dot_rr_init:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm2
    add $8, %rsi
    dec %rcx
    jnz .dot_rr_init
    movsd %xmm2, -64(%rbp)
    
    mov -104(%rbp), %r11
    test %r11, %r11
    jz .cg_exit_zero
    
    # p = r
    mov -32(%rbp), %rsi
    mov -40(%rbp), %rdi
    mov %r12, %rcx
.copy_p:
    movsd (%rsi), %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rsi
    add $8, %rdi
    dec %rcx
    jnz .copy_p
    
    xor %rcx, %rcx
.cg_loop:
    mov -104(%rbp), %r11
    cmp %rcx, %r11
    jge .cg_loop_end
    
    # Compute Ap
    mov -40(%rbp), %r8
    mov -48(%rbp), %r9
    
    mov %r12, %rax
.clear_ap:
    dec %rax
    xorpd %xmm0, %xmm0
    movsd %xmm0, (%r9,%rax,8)
    jnz .clear_ap
    
    xor %rdx, %rdx
.lapl2_i:
    cmp %rdx, %r13
    jge .lapl2_done
    xor %r10, %r10
.lapl2_j:
    cmp %r10, %r14
    jge .lapl2_ni
    xor %rbx, %rbx
.lapl2_k:
    cmp %rbx, %r15
    jge .lapl2_nj
    
    mov %rdx, %rax
    imul %r14, %rax
    add %r10, %rax
    imul %r15, %rax
    add %rbx, %rax
    
    movsd (%r8,%rax,8), %xmm0
    mulsd .const_6(%rip), %xmm0
    movsd %xmm0, %xmm1
    
    cmp $0, %rdx
    je .skip2_im1
    mov %rax, %r11
    sub -56(%rbp), %r11
    movsd (%r8,%r11,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_im1:
    
    mov %rdx, %r11
    inc %r11
    cmp %r11, %r13
    jbe .skip2_ip1
    mov %rax, %r11
    add -56(%rbp), %r11
    movsd (%r8,%r11,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_ip1:
    
    cmp $0, %r10
    je .skip2_jm1
    mov %rax, %r11
    sub %r15, %r11
    movsd (%r8,%r11,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_jm1:
    
    mov %r10, %r11
    inc %r11
    cmp %r11, %r14
    jbe .skip2_jp1
    mov %rax, %r11
    add %r15, %r11
    movsd (%r8,%r11,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_jp1:
    
    cmp $0, %rbx
    je .skip2_km1
    mov %rax, %r11
    dec %r11
    movsd (%r8,%r11,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_km1:
    
    mov %rbx, %r11
    inc %r11
    cmp %r11, %r15
    jbe .skip2_kp1
    mov %rax, %r11
    inc %r11
    movsd (%r8,%r11,8), %xmm0
    subsd %xmm0, %xmm1
.skip2_kp1:
    
    movsd %xmm1, (%r9,%rax,8)
    inc %rbx
    jmp .lapl2_k
.lapl2_nj:
    inc %r10
    jmp .lapl2_j
.lapl2_ni:
    inc %rdx
    jmp .lapl2_i
    
.lapl2_done:
    # Compute p.Ap
    xorpd %xmm3, %xmm3
    mov -40(%rbp), %rsi
    mov -48(%rbp), %rdi
    mov %r12, %rax
.dot_pAp:
    movsd (%rsi), %xmm0
    mulsd (%rdi), %xmm0
    addsd %xmm0, %xmm3
    add $8, %rsi
    add $8, %rdi
    dec %rax
    jnz .dot_pAp
    movsd %xmm3, -72(%rbp)
    
    # alpha = r.r / p.Ap
    movsd -64(%rbp), %xmm0
    movsd -72(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp)
    
    # x += alpha*p
    mov -16(%rbp), %rdi
    mov -40(%rbp), %rsi
    movsd %xmm0, %xmm4
    mov %r12, %rax
.axpy_x:
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    mulsd %xmm4, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rdi
    add $8, %rsi
    dec %rax
    jnz .axpy_x
    
    # r -= alpha*Ap
    mov -32(%rbp), %rdi
    mov -48(%rbp), %rsi
    movsd -80(%rbp), %xmm4
    mov %r12, %rax
.axpy_r:
    movsd (%rdi), %xmm0
    movsd (%rsi), %xmm1
    mulsd %xmm4, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rdi
    add $8, %rsi
    dec %rax
    jnz .axpy_r
    
    # Compute new r.r
    xorpd %xmm5, %xmm5
    mov -32(%rbp), %rsi
    mov %r12, %rax
.dot_rr_new:
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm0
    addsd %xmm0, %xmm5
    add $8, %rsi
    dec %rax
    jnz .dot_rr_new
    movsd %xmm5, -88(%rbp)
    
    # Check if last iteration
    inc %rcx
    mov -104(%rbp), %r11
    cmp %rcx, %r11
    je .cg_next_iter_skip_beta
    
    # beta = new_r.r / old_r.r
    movsd -88(%rbp), %xmm0
    movsd -64(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -96(%rbp)
    
    # p = r + beta*p
    mov -40(%rbp), %rdi
    mov -32(%rbp), %rsi
    movsd %xmm0, %xmm6
    mov %r12, %rax
.update_p:
    movsd (%rdi), %xmm0
    mulsd %xmm6, %xmm0
    movsd (%rsi), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)
    add $8, %rdi
    add $8, %rsi
    dec %rax
    jnz .update_p
    
    # Update old r.r
    movsd -88(%rbp), %xmm0
    movsd %xmm0, -64(%rbp)
    
.cg_next_iter_skip_beta:
    jmp .cg_loop
    
.cg_loop_end:
    movsd -88(%rbp), %xmm0
    jmp .cg_exit

.cg_exit_zero:
    movsd -64(%rbp), %xmm0
    
.cg_exit:
    add $168, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.const_6:
    .double 6.0
