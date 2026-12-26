.text

# dot_product helper: rdi=n, rsi=a, rdx=b, returns in xmm0
dot_product:
    xor %rax, %rax
    pxor %xmm0, %xmm0
.dot_loop:
    cmp %rdi, %rax
    jge .dot_end
    movsd (%rsi, %rax, 8), %xmm1
    movsd (%rdx, %rax, 8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rax
    jmp .dot_loop
.dot_end:
    ret

# apply operator: rdi=nx, rsi=ny, rdx=nz, rcx=u, r8=v
apply_op:
    push %rbx
    push %r12
    push %r13
    
    mov %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r13              # r13 = ny*nz
    
    xor %r9, %r9                # i
.loop_i:
    cmp %rdi, %r9
    jge .loop_i_end
    
    xor %r10, %r10              # j
.loop_j:
    cmp %rsi, %r10
    jge .loop_j_end
    
    xor %r11, %r11              # k
.loop_k:
    cmp %rdx, %r11
    jge .loop_k_end
    
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    imul %rdx, %rax
    add %r11, %rax              # rax = c
    
    movsd (%rcx, %rax, 8), %xmm0
    mulsd .six(%rip), %xmm0
    
    cmp $0, %r9
    je .skip_im
    mov %rax, %rbx
    sub %r13, %rbx
    movsd (%rcx, %rbx, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_im:
    
    mov %r9, %rbx
    inc %rbx
    cmp %rdi, %rbx
    jge .skip_ip
    mov %rax, %rbx
    add %r13, %rbx
    movsd (%rcx, %rbx, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip:
    
    cmp $0, %r10
    je .skip_jm
    mov %rax, %rbx
    sub %rdx, %rbx
    movsd (%rcx, %rbx, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm:
    
    mov %r10, %rbx
    inc %rbx
    cmp %rsi, %rbx
    jge .skip_jp
    mov %rax, %rbx
    add %rdx, %rbx
    movsd (%rcx, %rbx, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp:
    
    cmp $0, %r11
    je .skip_km
    mov %rax, %rbx
    dec %rbx
    movsd (%rcx, %rbx, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_km:
    
    mov %r11, %rbx
    inc %rbx
    cmp %rdx, %rbx
    jge .skip_kp
    mov %rax, %rbx
    inc %rbx
    movsd (%rcx, %rbx, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_kp:
    
    mov %r9, %rax
    imul %rsi, %rax
    add %r10, %rax
    imul %rdx, %rax
    add %r11, %rax
    movsd %xmm0, (%r8, %rax, 8)
    
    inc %r11
    jmp .loop_k
.loop_k_end:
    inc %r10
    jmp .loop_j
.loop_j_end:
    inc %r9
    jmp .loop_i
.loop_i_end:
    pop %r13
    pop %r12
    pop %rbx
    ret

.globl cg
cg:
    # rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 8(rsp)=work
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, -8(%rbp)          # nx
    mov %rsi, -16(%rbp)         # ny
    mov %rdx, -24(%rbp)         # nz
    mov %rcx, -32(%rbp)         # iters
    mov %r8, -40(%rbp)          # b
    mov %r9, -48(%rbp)          # x
    
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, -56(%rbp)         # n
    
    mov 16(%rbp), %r12          # work pointer
    mov %r12, %r13              # r13 = r
    mov %rax, %r14
    lea (%r12, %r14, 8), %r14   # r14 = p
    mov %r14, %r15
    add -56(%rbp), %r15
    add -56(%rbp), %r15         # r15 = q
    
    # apply(nx, ny, nz, x, q)
    mov -8(%rbp), %rdi
    mov -16(%rbp), %rsi
    mov -24(%rbp), %rdx
    mov -48(%rbp), %rcx
    mov %r15, %r8
    call apply_op
    
    # Initialize r, p
    mov -56(%rbp), %rcx
    mov -40(%rbp), %r8
    xor %rax, %rax
.init_loop:
    cmp %rcx, %rax
    jge .init_done
    movsd (%r8, %rax, 8), %xmm0
    movsd (%r15, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r13, %rax, 8)
    movsd %xmm0, (%r14, %rax, 8)
    inc %rax
    jmp .init_loop
.init_done:
    
    # rr = dot(r, r)
    mov -56(%rbp), %rdi
    mov %r13, %rsi
    mov %r13, %rdx
    call dot_product
    movsd %xmm0, -64(%rbp)
    
    xor %r10, %r10              # it
.iter_loop:
    cmp -32(%rbp), %r10
    jge .iter_done
    
    # apply(nx, ny, nz, p, q)
    mov -8(%rbp), %rdi
    mov -16(%rbp), %rsi
    mov -24(%rbp), %rdx
    mov %r14, %rcx
    mov %r15, %r8
    call apply_op
    
    # alpha = rr / dot(p, q)
    mov -56(%rbp), %rdi
    mov %r14, %rsi
    mov %r15, %rdx
    call dot_product
    movsd -64(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -48(%rbp)      # Save alpha
    
    # x += alpha * p; r -= alpha * q
    mov -56(%rbp), %rcx
    xor %rax, %rax
.update_loop:
    cmp %rcx, %rax
    jge .update_done
    
    movsd -48(%rbp), %xmm0
    movsd (%r14, %rax, 8), %xmm1
    mulsd %xmm1, %xmm0
    movsd (-48(%rbp), %r9), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (-48(%rbp), %r9)
    
    movsd -48(%rbp), %xmm0
    movsd (%r15, %rax, 8), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%r13, %rax, 8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%r13, %rax, 8)
    
    inc %rax
    jmp .update_loop
.update_done:
    
    # rr_new = dot(r, r)
    mov -56(%rbp), %rdi
    mov %r13, %rsi
    mov %r13, %rdx
    call dot_product
    movsd %xmm0, %xmm2
    
    # beta = rr_new / rr
    movsd -64(%rbp), %xmm1
    divsd %xmm1, %xmm2
    movsd %xmm2, -48(%rbp)      # Save beta
    movsd %xmm0, -64(%rbp)      # rr = rr_new
    
    # p = r + beta * p
    mov -56(%rbp), %rcx
    xor %rax, %rax
.p_update_loop:
    cmp %rcx, %rax
    jge .p_update_done
    
    movsd -48(%rbp), %xmm0
    movsd (%r14, %rax, 8), %xmm1
    mulsd %xmm1, %xmm0
    movsd (%r13, %rax, 8), %xmm1
    addsd %xmm0, %xmm1
    movsd %xmm1, (%r14, %rax, 8)
    
    inc %rax
    jmp .p_update_loop
.p_update_done:
    
    inc %r10
    jmp .iter_loop
    
.iter_done:
    movsd -64(%rbp), %xmm0
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

.section .rodata
.six:
    .double 6.0
