.globl cg

cg:
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 16(%rsp)=work
    # System V ABI: stack must be 16-byte aligned before call
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp           # Local space: -8(n), -16(r_ptr), -24(p_ptr), -32(Ap_ptr), -40(r_dot_r), -48(beta)
    
    # Align stack to 16 bytes: we pushed 7*8=56 bytes, so %rsp is 8 mod 16. Need 8 more.
    and $-16, %rsp
    sub $8, %rsp
    
    mov %rdi, %r12         # nx
    mov %rsi, %r13         # ny
    mov %rdx, %r14         # nz
    mov %rcx, %r15         # iters
    mov %r8, %rbx          # b
    mov %r9, %r8           # x
    mov 96(%rbp), %r9      # work (16 + 7*8 + 48 = 96 from original %rsp perspective)
    
    # Compute n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)     # n
    
    # Setup pointers: r=work, p=work+n*8, Ap=work+2*n*8
    mov %r9, -16(%rbp)     # r pointer = work
    mov %rax, %rcx
    shl $3, %rcx
    add %r9, %rcx
    mov %rcx, -24(%rbp)    # p pointer
    mov %rax, %rcx
    shl $4, %rcx
    add %r9, %rcx
    mov %rcx, -32(%rbp)    # Ap pointer
    
    # Compute Ax into Ap as temp storage
    mov -32(%rbp), %rdi    # Ap (output)
    mov %r8, %rsi          # x (input)
    mov %r12, %rdx         # nx
    mov %r13, %rcx         # ny
    call compute_Ax
    
    # r = b - Ax (element-wise)
    mov -8(%rbp), %rcx
    xor %rax, %rax
.init_r_loop:
    cmp %rcx, %rax
    jge .init_r_done
    movsd (%rbx, %rax, 8), %xmm0
    mov -32(%rbp), %r9
    subsd (%r9, %rax, 8), %xmm0
    mov -16(%rbp), %r9
    movsd %xmm0, (%r9, %rax, 8)
    add $1, %rax
    jmp .init_r_loop
.init_r_done:
    
    # p = r
    mov -8(%rbp), %rcx
    xor %rax, %rax
.init_p_loop:
    cmp %rcx, %rax
    jge .init_p_done
    mov -16(%rbp), %r9
    mov -24(%rbp), %r10
    movsd (%r9, %rax, 8), %xmm0
    movsd %xmm0, (%r10, %rax, 8)
    add $1, %rax
    jmp .init_p_loop
.init_p_done:
    
    xor %r10, %r10         # iteration counter
.cg_loop:
    cmp %r15, %r10
    jge .cg_done
    
    # r_dot_r = dot(r, r)
    mov -16(%rbp), %rdi
    mov -8(%rbp), %rsi
    call dotp_self
    movsd %xmm0, -40(%rbp)
    
    # Ap = A*p
    mov -32(%rbp), %rdi
    mov -24(%rbp), %rsi
    mov %r12, %rdx
    mov %r13, %rcx
    call compute_Ax
    
    # p_dot_Ap = dot(p, Ap)
    mov -24(%rbp), %rdi
    mov -32(%rbp), %rsi
    mov -8(%rbp), %rdx
    call dotp_two
    
    # alpha = r_dot_r / p_dot_Ap
    movsd -40(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, %xmm0    # xmm0 = alpha
    
    # x += alpha*p
    mov %r8, %rdi          # x
    mov -24(%rbp), %rsi    # p
    mov -8(%rbp), %rdx     # n
    call axpy_add
    
    # r -= alpha*Ap
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, %xmm0    # xmm0 = -alpha
    mov -16(%rbp), %rdi    # r
    mov -32(%rbp), %rsi    # Ap
    mov -8(%rbp), %rdx     # n
    call axpy_add
    
    # new_r_dot_r = dot(r, r)
    mov -16(%rbp), %rdi
    mov -8(%rbp), %rsi
    call dotp_self
    movsd %xmm0, -48(%rbp)
    
    # beta = new_r_dot_r / r_dot_r
    movsd -48(%rbp), %xmm0
    divsd -40(%rbp), %xmm0
    movsd %xmm0, -48(%rbp)
    
    # p = r + beta*p
    mov -24(%rbp), %rdi    # p
    mov -16(%rbp), %rsi    # r
    mov -8(%rbp), %rdx     # n
    movsd -48(%rbp), %xmm0 # beta
    call update_p
    
    add $1, %r10
    jmp .cg_loop
    
.cg_done:
    # Return r_dot_r = dot(r, r)
    mov -16(%rbp), %rdi
    mov -8(%rbp), %rsi
    call dotp_self
    
    add $8, %rsp
    add $48, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

# dotp_self: compute v^T * v
# rdi = vector, rsi = length
# returns result in xmm0
dotp_self:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.dotp_self_loop:
    cmp %rsi, %rax
    jge .dotp_self_end
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    add $1, %rax
    jmp .dotp_self_loop
.dotp_self_end:
    ret

# dotp_two: compute u^T * v
# rdi = u, rsi = v, rdx = length
# returns result in xmm0
dotp_two:
    xorpd %xmm0, %xmm0
    xor %rax, %rax
.dotp_two_loop:
    cmp %rdx, %rax
    jge .dotp_two_end
    movsd (%rdi, %rax, 8), %xmm1
    mulsd (%rsi, %rax, 8), %xmm1
    addsd %xmm1, %xmm0
    add $1, %rax
    jmp .dotp_two_loop
.dotp_two_end:
    ret

# axpy_add: y = y + alpha*x
# xmm0 = alpha, rdi = y, rsi = x, rdx = length
axpy_add:
    xor %rax, %rax
.axpy_loop:
    cmp %rdx, %rax
    jge .axpy_end
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdi, %rax, 8), %xmm1
    movsd %xmm1, (%rdi, %rax, 8)
    add $1, %rax
    jmp .axpy_loop
.axpy_end:
    ret

# update_p: p = r + beta*p
# rdi = p, rsi = r, rdx = n, xmm0 = beta
update_p:
    xor %rax, %rax
.updp_loop:
    cmp %rdx, %rax
    jge .updp_end
    movsd (%rdi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rsi, %rax, 8), %xmm1
    movsd %xmm1, (%rdi, %rax, 8)
    add $1, %rax
    jmp .updp_loop
.updp_end:
    ret

# compute_Ax: compute A*x where A is 7-point Laplacian
# rdi = output (Ax), rsi = input (x), rdx = nx, rcx = ny, r14 = nz
compute_Ax:
    push %rbx
    push %r12
    mov %rdx, %r12         # r12 = nx
    mov %rcx, %rbx         # rbx = ny
    mov %r14, %rcx         # rcx = nz
    
    xor %r8, %r8           # i loop
.cax_i_loop:
    cmp %r12, %r8
    jge .cax_end
    
    xor %r9, %r9           # j loop
.cax_j_loop:
    cmp %rbx, %r9
    jge .cax_i_next
    
    xor %r10, %r10         # k loop
.cax_k_loop:
    cmp %rcx, %r10
    jge .cax_j_next
    
    # Compute linear index: (i*ny + j)*nz + k
    mov %r8, %rax
    imul %rbx, %rax
    add %r9, %rax
    imul %rcx, %rax
    add %r10, %rax
    
    # Load diagonal: 6*x[i,j,k]
    movsd (%rsi, %rax, 8), %xmm0
    mulsd .L_six(%rip), %xmm0
    
    # Subtract x[i-1,j,k]
    cmp $0, %r8
    je .skip_im
    mov %r8, %r11
    dec %r11
    imul %rbx, %r11
    add %r9, %r11
    imul %rcx, %r11
    add %r10, %r11
    subsd (%rsi, %r11, 8), %xmm0
.skip_im:
    
    # Subtract x[i+1,j,k]
    mov %r8, %r11
    inc %r11
    cmp %r12, %r11
    jge .skip_ip
    dec %r11
    inc %r11
    imul %rbx, %r11
    add %r9, %r11
    imul %rcx, %r11
    add %r10, %r11
    subsd (%rsi, %r11, 8), %xmm0
.skip_ip:
    
    # Subtract x[i,j-1,k]
    cmp $0, %r9
    je .skip_jm
    mov %r8, %r11
    imul %rbx, %r11
    mov %r9, %r13
    dec %r13
    add %r13, %r11
    imul %rcx, %r11
    add %r10, %r11
    subsd (%rsi, %r11, 8), %xmm0
.skip_jm:
    
    # Subtract x[i,j+1,k]
    mov %r9, %r11
    inc %r11
    cmp %rbx, %r11
    jge .skip_jp
    mov %r8, %r11
    imul %rbx, %r11
    mov %r9, %r13
    inc %r13
    add %r13, %r11
    imul %rcx, %r11
    add %r10, %r11
    subsd (%rsi, %r11, 8), %xmm0
.skip_jp:
    
    # Subtract x[i,j,k-1]
    cmp $0, %r10
    je .skip_km
    mov %r8, %r11
    imul %rbx, %r11
    add %r9, %r11
    imul %rcx, %r11
    mov %r10, %r13
    dec %r13
    add %r13, %r11
    subsd (%rsi, %r11, 8), %xmm0
.skip_km:
    
    # Subtract x[i,j,k+1]
    mov %r10, %r11
    inc %r11
    cmp %rcx, %r11
    jge .skip_kp
    mov %r8, %r11
    imul %rbx, %r11
    add %r9, %r11
    imul %rcx, %r11
    mov %r10, %r13
    inc %r13
    add %r13, %r11
    subsd (%rsi, %r11, 8), %xmm0
.skip_kp:
    
    # Store result
    mov %r8, %rax
    imul %rbx, %rax
    add %r9, %rax
    imul %rcx, %rax
    add %r10, %rax
    movsd %xmm0, (%rdi, %rax, 8)
    
    inc %r10
    jmp .cax_k_loop
    
.cax_j_next:
    inc %r9
    jmp .cax_j_loop
    
.cax_i_next:
    inc %r8
    jmp .cax_i_loop
    
.cax_end:
    pop %r12
    pop %rbx
    ret

.data
.align 8
.L_six: .double 6.0
