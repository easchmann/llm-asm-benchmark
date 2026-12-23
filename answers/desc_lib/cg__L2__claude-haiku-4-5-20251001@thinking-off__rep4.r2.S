.globl cg

cg:
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x, 16(%rsp)=work
    push %rbp
    mov %rsp, %rbp
    sub $64, %rsp          # Allocate space for local variables
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12         # nx
    mov %rsi, %r13         # ny
    mov %rdx, %r14         # nz
    mov %rcx, %r15         # iters
    mov %r8, %rbx          # b
    mov %r9, -8(%rbp)      # x
    mov 16(%rbp), %r8      # work
    mov %r8, -16(%rbp)     # save work
    
    # Compute n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -24(%rbp)    # n
    
    # Setup pointers: r=work, p=work+n*8, Ap=work+2*n*8
    mov %r8, -32(%rbp)     # r pointer
    mov %rax, %rcx
    shl $3, %rcx
    add %r8, %rcx
    mov %rcx, -40(%rbp)    # p pointer
    mov %rax, %rcx
    shl $4, %rcx
    add %r8, %rcx
    mov %rcx, -48(%rbp)    # Ap pointer
    
    # Compute Ax into Ap as temp storage
    mov -48(%rbp), %rdi    # Ap (output)
    mov -8(%rbp), %rsi     # x (input)
    call compute_Ax
    
    # r = b - Ax (element-wise)
    mov -24(%rbp), %rcx
    xor %rax, %rax
.init_r_loop:
    cmp %rcx, %rax
    jge .init_r_done
    movsd (%rbx, %rax, 8), %xmm0
    mov -48(%rbp), %r8
    subsd (%r8, %rax, 8), %xmm0
    mov -32(%rbp), %r8
    movsd %xmm0, (%r8, %rax, 8)
    add $1, %rax
    jmp .init_r_loop
.init_r_done:
    
    # p = r
    mov -24(%rbp), %rcx
    xor %rax, %rax
.init_p_loop:
    cmp %rcx, %rax
    jge .init_p_done
    mov -32(%rbp), %r8
    mov -40(%rbp), %r9
    movsd (%r8, %rax, 8), %xmm0
    movsd %xmm0, (%r9, %rax, 8)
    add $1, %rax
    jmp .init_p_loop
.init_p_done:
    
    xor %r10, %r10         # iteration counter
.cg_loop:
    cmp %r15, %r10
    jge .cg_done
    
    # r_dot_r = dot(r, r)
    mov -32(%rbp), %rdi
    mov -24(%rbp), %rsi
    call dotp_self
    movsd %xmm0, -56(%rbp)
    
    # Ap = A*p
    mov -48(%rbp), %rdi
    mov -40(%rbp), %rsi
    call compute_Ax
    
    # p_dot_Ap = dot(p, Ap)
    mov -40(%rbp), %rdi
    mov -48(%rbp), %rsi
    mov -24(%rbp), %rdx
    call dotp_two
    movsd %xmm0, -64(%rbp)
    
    # alpha = r_dot_r / p_dot_Ap
    movsd -56(%rbp), %xmm0
    divsd -64(%rbp), %xmm0
    movsd %xmm0, -72(%rbp)
    
    # x += alpha*p
    movsd -72(%rbp), %xmm0
    mov -8(%rbp), %rdi
    mov -40(%rbp), %rsi
    mov -24(%rbp), %rdx
    call axpy
    
    # r -= alpha*Ap  (equivalent to r += (-alpha)*Ap)
    movsd -72(%rbp), %xmm0
    xorpd %xmm1, %xmm1
    subsd %xmm0, %xmm1
    mov -32(%rbp), %rdi
    mov -48(%rbp), %rsi
    mov -24(%rbp), %rdx
    movsd %xmm1, %xmm0
    call axpy
    
    # new_r_dot_r = dot(r, r)
    mov -32(%rbp), %rdi
    mov -24(%rbp), %rsi
    call dotp_self
    movsd %xmm0, -80(%rbp)
    
    # beta = new_r_dot_r / r_dot_r
    movsd -80(%rbp), %xmm0
    divsd -56(%rbp), %xmm0
    movsd %xmm0, -88(%rbp)
    
    # p = r + beta*p
    movsd -88(%rbp), %xmm0
    mov -40(%rbp), %rdi
    mov -32(%rbp), %rsi
    mov -24(%rbp), %rdx
    call updp
    
    add $1, %r10
    jmp .cg_loop
    
.cg_done:
    # Return r_dot_r
    mov -32(%rbp), %rdi
    mov -24(%rbp), %rsi
    call dotp_self
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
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

# axpy: y = y + alpha*x
# xmm0 = alpha, rdi = y, rsi = x, rdx = length
axpy:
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

# updp: p = p + alpha*r
# xmm0 = alpha, rdi = p, rsi = r, rdx = length
updp:
    xor %rax, %rax
.updp_loop:
    cmp %rdx, %rax
    jge .updp_end
    movsd (%rsi, %rax, 8), %xmm1
    mulsd %xmm0, %xmm1
    addsd (%rdi, %rax, 8), %xmm1
    movsd %xmm1, (%rdi, %rax, 8)
    add $1, %rax
    jmp .updp_loop
.updp_end:
    ret

# compute_Ax: compute A*x where A is 7-point Laplacian
# rdi = output (Ax), rsi = input (x)
# uses: r12=nx, r13=ny, r14=nz, -24(%rbp)=n
compute_Ax:
    push %rbx
    push %r8
    push %r9
    push %r10
    push %r11
    
    mov -24(%rbp), %rbx    # n
    xor %rcx, %rcx         # linear index
    
.cax_loop:
    cmp %rbx, %rcx
    jge .cax_end
    
    # Convert linear index to (i, j, k)
    # i = rcx / (ny*nz), j = (rcx % (ny*nz)) / nz, k = rcx % nz
    mov %rcx, %rax
    mov %r13, %r8
    imul %r14, %r8         # r8 = ny*nz
    xor %rdx, %rdx
    div %r8
    mov %rax, %r8          # r8 = i
    mov %rdx, %rax         # rax = rcx % (ny*nz)
    
    xor %rdx, %rdx
    mov %r14, %r9
    div %r9
    mov %rax, %r9          # r9 = j
    mov %rdx, %r10         # r10 = k
    
    # Load diagonal: 6*x[i,j,k]
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rsi, %rax, 8), %xmm0
    mulsd .L_six(%rip), %xmm0
    
    # Subtract neighbor i-1
    cmp $0, %r8
    je .skip_im
    mov %r8, %rax
    dec %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_im:
    
    # Subtract neighbor i+1
    mov %r8, %rax
    inc %rax
    cmp %r12, %rax
    jge .skip_ip
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip:
    
    # Subtract neighbor j-1
    cmp $0, %r9
    je .skip_jm
    mov %r8, %rax
    imul %r13, %rax
    mov %r9, %r11
    dec %r11
    add %r11, %rax
    imul %r14, %rax
    add %r10, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm:
    
    # Subtract neighbor j+1
    mov %r9, %rax
    inc %rax
    cmp %r13, %rax
    jge .skip_jp
    mov %r8, %r11
    imul %r13, %r11
    add %rax, %r11
    imul %r14, %r11
    add %r10, %r11
    movsd (%rsi, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp:
    
    # Subtract neighbor k-1
    cmp $0, %r10
    je .skip_km
    mov %r8, %rax
    imul %r13, %rax
    add %r9, %rax
    imul %r14, %rax
    mov %r10, %r11
    dec %r11
    add %r11, %rax
    movsd (%rsi, %rax, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_km:
    
    # Subtract neighbor k+1
    mov %r10, %rax
    inc %rax
    cmp %r14, %rax
    jge .skip_kp
    mov %r8, %r11
    imul %r13, %r11
    add %r9, %r11
    imul %r14, %r11
    add %rax, %r11
    movsd (%rsi, %r11, 8), %xmm1
    subsd %xmm1, %xmm0
.skip_kp:
    
    movsd %xmm0, (%rdi, %rcx, 8)
    inc %rcx
    jmp .cax_loop
    
.cax_end:
    pop %r11
    pop %r10
    pop %r9
    pop %r8
    pop %rbx
    ret

.data
.align 8
.L_six: .double 6.0
