.globl cg

.section .text
cg:
    push %rbp
    mov %rsp, %rbp
    sub $200, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=nx, rsi=ny, rdx=nz, rcx=iters, r8=b, r9=x
    # Stack: 16(%rbp)=work
    
    mov %rdi, -8(%rbp)      # nx
    mov %rsi, -16(%rbp)     # ny
    mov %rdx, -24(%rbp)     # nz
    mov %rcx, -32(%rbp)     # iters
    mov %r8, -40(%rbp)      # b
    mov %r9, -48(%rbp)      # x
    mov 16(%rbp), %rax
    mov %rax, -56(%rbp)     # work
    
    # n = nx*ny*nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, -64(%rbp)     # n
    
    # Set up pointers: r, p, Ap in work array
    mov -56(%rbp), %r11
    mov %r11, -72(%rbp)     # r = work
    lea (%r11, %rax, 8), %r12
    mov %r12, -80(%rbp)     # p = work + n*8
    lea (%r12, %rax, 8), %r13
    mov %r13, -88(%rbp)     # Ap = work + 2*n*8
    
    # Compute r = b - A*x
    mov -8(%rbp), %rdi      # nx
    mov -16(%rbp), %rsi     # ny
    mov -24(%rbp), %rdx     # nz
    mov -40(%rbp), %rcx     # b
    mov -48(%rbp), %r8      # x
    mov -72(%rbp), %r9      # r
    call .compute_r_inline
    
    # Copy r to p: p = r
    mov -72(%rbp), %rdi     # r
    mov -80(%rbp), %rsi     # p
    mov -64(%rbp), %rdx     # n
    call .copy_inline
    
    # Check if iters == 0
    cmp $0, -32(%rbp)
    je .return_rr
    
    xor %r15, %r15          # iteration counter
.loop:
    cmp -32(%rbp), %r15
    jge .end_loop
    
    # Compute rr = r.r
    mov -72(%rbp), %rdi     # r
    mov -64(%rbp), %rsi     # n
    call .dot_inline
    movsd %xmm0, -96(%rbp)  # rr
    
    # Compute Ap = A*p
    mov -8(%rbp), %rdi      # nx
    mov -16(%rbp), %rsi     # ny
    mov -24(%rbp), %rdx     # nz
    mov -80(%rbp), %rcx     # p
    mov -88(%rbp), %r8      # Ap
    call .apply_laplacian_inline
    
    # Compute pAp = p.Ap
    mov -80(%rbp), %rdi     # p
    mov -88(%rbp), %rsi     # Ap
    mov -64(%rbp), %rdx     # n
    call .dot2_inline
    movsd %xmm0, -104(%rbp) # pAp
    
    # Compute alpha = rr / pAp
    movsd -96(%rbp), %xmm0
    movsd -104(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -112(%rbp) # alpha
    
    # Update x: x += alpha * p
    mov -48(%rbp), %rdi     # x
    mov -80(%rbp), %rsi     # p
    movsd -112(%rbp), %xmm0 # alpha
    mov -64(%rbp), %rdx     # n
    call .axpy_inline
    
    # Update r: r -= alpha * Ap
    mov -72(%rbp), %rdi     # r
    mov -88(%rbp), %rsi     # Ap
    movsd -112(%rbp), %xmm0 # alpha
    movapd %xmm0, %xmm1
    xorpd %xmm0, %xmm0
    subsd %xmm1, %xmm0      # -alpha
    mov -64(%rbp), %rdx     # n
    call .axpy_inline
    
    # Compute new_rr = r.r
    mov -72(%rbp), %rdi     # r
    mov -64(%rbp), %rsi     # n
    call .dot_inline
    movsd %xmm0, -120(%rbp) # new_rr
    
    # Compute beta = new_rr / rr
    movsd -120(%rbp), %xmm0
    movsd -96(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -128(%rbp) # beta
    
    # Update p: p = r + beta * p
    # First, scale p by beta and store in temp
    mov -80(%rbp), %rdi     # p (destination)
    mov -80(%rbp), %rsi     # p (source)
    movsd -128(%rbp), %xmm0 # beta
    mov -64(%rbp), %rdx     # n
    
    xor %rcx, %rcx
.scale_p_loop:
    cmp %rdx, %rcx
    jge .scale_p_done
    movsd (%rsi, %rcx, 8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rdi, %rcx, 8)
    inc %rcx
    jmp .scale_p_loop
.scale_p_done:
    
    # Now add r to p: p += r
    mov -80(%rbp), %rdi     # p
    mov -72(%rbp), %rsi     # r
    mov -64(%rbp), %rdx     # n
    
    xor %rcx, %rcx
.add_r_loop:
    cmp %rdx, %rcx
    jge .add_r_done
    movsd (%rdi, %rcx, 8), %xmm0
    movsd (%rsi, %rcx, 8), %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi, %rcx, 8)
    inc %rcx
    jmp .add_r_loop
.add_r_done:
    
    inc %r15
    jmp .loop
    
.end_loop:
.return_rr:
    # Return r.r
    mov -72(%rbp), %rdi     # r
    mov -64(%rbp), %rsi     # n
    call .dot_inline
    
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $200, %rsp
    pop %rbp
    ret

.dot_inline:
    # rdi = vector, rsi = n
    # Returns dot product (self-dot)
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
    # rdi = vector1, rsi = vector2, rdx = n
    # Returns dot product of vector1 and vector2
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
    # rdi = dest, rsi = src, rdx = n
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
    # rdi = dest (y), rsi = vector (x), xmm0 = alpha, rdx = n
    # Performs y += alpha * x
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
    
    movsd (%rcx, %rbx, 8), %xmm0  # b[ijk]
    movsd (%r8, %rbx, 8), %xmm1  # x[ijk]
    movsd %xmm1, %xmm2
    mulsd .six(%rip), %xmm2
    subsd %xmm2, %xmm0            # b[ijk] - 6*x[ijk]
    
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
    
    movsd (%rcx, %rbx, 8), %xmm0  # p[ijk]
    mulsd .six(%rip), %xmm0        # 6*p[ijk]
    
    # Subtract p[i-1,j,k]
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
    
    # Subtract p[i+1,j,k]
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
    
    # Subtract p[i,j-1,k]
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
    
    # Subtract p[i,j+1,k]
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
    
    # Subtract p[i,j,k-1]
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
    
    # Subtract p[i,j,k+1]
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
