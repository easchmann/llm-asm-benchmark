.globl cg
.text

cg:
    push %rbp
    mov %rsp, %rbp
    sub $128, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments (System V AMD64 ABI)
    mov %rdi, %r12       # nx
    mov %rsi, %r13       # ny  
    mov %rdx, %r14       # nz
    mov %rcx, %r15       # iters
    mov %r8, %rbx        # b pointer
    mov %r9, %r10        # x pointer
    mov 56(%rbp), %r11   # work pointer
    
    # Compute n = nx*ny*nz
    mov %r12, %rax
    imul %r13, %rax
    imul %r14, %rax
    mov %rax, -8(%rbp)   # n
    
    # Setup pointers into work array
    # r = work, p = work+n, Ap = work+2n (in bytes)
    mov %r11, -16(%rbp)  # save work
    lea 0(%r11), %r8     # r pointer
    mov %rax, %rcx
    shl $3, %rcx         # n*8 bytes
    lea (%r11,%rcx), %r9 # p = work + n*8
    lea (%r9,%rcx), %rax # Ap = work + 2n*8
    mov %rax, -24(%rbp)  # save Ap pointer
    mov %r9, -32(%rbp)   # save p pointer
    mov %r8, -40(%rbp)   # save r pointer
    
    # Initialize: compute r = b - A*x
    # We need to compute A*x first
    xor %rsi, %rsi       # index counter
    mov -8(%rbp), %rcx   # n
    
.init_ax_loop:
    cmp %rcx, %rsi
    jge .ax_done
    
    # Convert linear index rsi to (i,j,k)
    mov %rsi, %rax
    
    # k = index % nz
    mov %rax, %rdx
    mov %r14, %rax
    xor %edx, %edx
    mov %rsi, %rax
    mov %r14, %rcx
    mov %rax, %rdx
    xor %edx, %edx
    div %rcx
    mov %rdx, %r8        # k in r8
    
    # i*ny + j = quotient
    mov %rax, %rdx
    mov %r13, %rcx
    xor %edx, %edx
    div %rcx
    mov %rax, %r9        # i in r9
    mov %rdx, %rax       # j in rax
    
    # Now compute A*x at (i,j,k)
    # Start with center: 6*x[i,j,k]
    mov %r9, %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    add %r8, %rcx        # linear index
    movsd (%r10,%rcx,8), %xmm0
    movsd .const6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Subtract neighbors
    # (i-1,j,k)
    mov %r9, %rcx
    cmp $0, %rcx
    jle .skip_im1
    mov %r9, %rcx
    dec %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    add %r8, %rcx
    movsd (%r10,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_im1:
    
    # (i+1,j,k)
    mov %r9, %rcx
    inc %rcx
    cmp %r12, %rcx
    jge .skip_ip1
    dec %rcx
    mov %r9, %rcx
    inc %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    add %r8, %rcx
    movsd (%r10,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_ip1:
    
    # (i,j-1,k)
    mov %rax, %rcx
    cmp $0, %rcx
    jle .skip_jm1
    mov %r9, %rcx
    imul %r13, %rcx
    mov %rax, %rdx
    dec %rdx
    add %rdx, %rcx
    imul %r14, %rcx
    add %r8, %rcx
    movsd (%r10,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jm1:
    
    # (i,j+1,k)
    mov %rax, %rcx
    inc %rcx
    cmp %r13, %rcx
    jge .skip_jp1
    mov %r9, %rcx
    imul %r13, %rcx
    mov %rax, %rdx
    inc %rdx
    add %rdx, %rcx
    imul %r14, %rcx
    add %r8, %rcx
    movsd (%r10,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_jp1:
    
    # (i,j,k-1)
    mov %r8, %rcx
    cmp $0, %rcx
    jle .skip_km1
    mov %r9, %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    mov %r8, %rdx
    dec %rdx
    add %rdx, %rcx
    movsd (%r10,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_km1:
    
    # (i,j,k+1)
    mov %r8, %rcx
    inc %rcx
    cmp %r14, %rcx
    jge .skip_kp1
    mov %r9, %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    mov %r8, %rdx
    inc %rdx
    add %rdx, %rcx
    movsd (%r10,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.skip_kp1:
    
    # Store A*x in temporary location and r = b - A*x
    mov -40(%rbp), %rcx  # r pointer
    mov %rsi, %rdx
    movsd (%rbx,%rdx,8), %xmm1
    subsd %xmm0, %xmm1
    movsd %xmm1, (%rcx,%rdx,8)
    
    inc %rsi
    mov -8(%rbp), %rcx
    jmp .init_ax_loop
    
.ax_done:
    # p = r (first iteration copy)
    xor %rsi, %rsi
    mov -8(%rbp), %rcx
    mov -40(%rbp), %r8   # r pointer
    mov -32(%rbp), %r9   # p pointer
    
.copy_rp:
    cmp %rcx, %rsi
    jge .copy_rp_done
    movsd (%r8,%rsi,8), %xmm0
    movsd %xmm0, (%r9,%rsi,8)
    inc %rsi
    jmp .copy_rp
    
.copy_rp_done:
    xor %r15, %r15       # iteration counter
    
.main_loop:
    mov -8(%rbp), %rcx
    cmp %r15, %rcx
    jle .done
    cmp %rcx, %r15
    jge .done
    
    # Compute r.r
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
    mov -40(%rbp), %r8   # r pointer
    mov -8(%rbp), %rcx
    
.rr_loop:
    cmp %rcx, %rsi
    jge .rr_done
    movsd (%r8,%rsi,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .rr_loop
    
.rr_done:
    movsd %xmm0, -48(%rbp)  # r.r
    
    # Compute A*p and store in Ap
    xor %rsi, %rsi
    mov -8(%rbp), %rcx
    mov -32(%rbp), %r9   # p pointer
    mov -24(%rbp), %rax  # Ap pointer
    
.ap_loop:
    cmp %rcx, %rsi
    jge .ap_done
    
    # Convert index to (i,j,k)
    mov %rsi, %rdx
    mov %rsi, %r8d
    mov %r14, %r11
    xor %edx, %edx
    mov %rsi, %rdx
    div %r11
    mov %rdx, %r8        # k
    
    mov %rax, %rdx
    mov %r13, %r11
    xor %edx, %edx
    div %r11
    mov %rax, %rbx       # i
    mov %rdx, %rax       # j
    
    # Compute A*p at (i,j,k)
    mov %rbx, %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    add %r8, %rcx
    movsd (%r9,%rcx,8), %xmm0
    movsd .const6(%rip), %xmm1
    mulsd %xmm1, %xmm0
    
    # Subtract neighbors
    mov %rbx, %rcx
    cmp $0, %rcx
    jle .ap_skip_im
    mov %rbx, %rcx
    dec %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    add %r8, %rcx
    movsd (%r9,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_im:
    
    mov %rbx, %rcx
    inc %rcx
    cmp %r12, %rcx
    jge .ap_skip_ip
    mov %rbx, %rcx
    inc %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    add %r8, %rcx
    movsd (%r9,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_ip:
    
    mov %rax, %rcx
    cmp $0, %rcx
    jle .ap_skip_jm
    mov %rbx, %rcx
    imul %r13, %rcx
    mov %rax, %rdx
    dec %rdx
    add %rdx, %rcx
    imul %r14, %rcx
    add %r8, %rcx
    movsd (%r9,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_jm:
    
    mov %rax, %rcx
    inc %rcx
    cmp %r13, %rcx
    jge .ap_skip_jp
    mov %rbx, %rcx
    imul %r13, %rcx
    mov %rax, %rdx
    inc %rdx
    add %rdx, %rcx
    imul %r14, %rcx
    add %r8, %rcx
    movsd (%r9,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_jp:
    
    mov %r8, %rcx
    cmp $0, %rcx
    jle .ap_skip_km
    mov %rbx, %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    mov %r8, %rdx
    dec %rdx
    add %rdx, %rcx
    movsd (%r9,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_km:
    
    mov %r8, %rcx
    inc %rcx
    cmp %r14, %rcx
    jge .ap_skip_kp
    mov %rbx, %rcx
    imul %r13, %rcx
    add %rax, %rcx
    imul %r14, %rcx
    mov %r8, %rdx
    inc %rdx
    add %rdx, %rcx
    movsd (%r9,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
.ap_skip_kp:
    
    movsd %xmm0, (%rax,%rsi,8)
    inc %rsi
    mov -8(%rbp), %rcx
    jmp .ap_loop
    
.ap_done:
    # Compute p.Ap
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
    mov -32(%rbp), %r8   # p pointer
    mov -24(%rbp), %r9   # Ap pointer
    mov -8(%rbp), %rcx
    
.pap_loop:
    cmp %rcx, %rsi
    jge .pap_done
    movsd (%r8,%rsi,8), %xmm1
    movsd (%r9,%rsi,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .pap_loop
    
.pap_done:
    movsd %xmm0, -56(%rbp)  # p.Ap
    
    # alpha = r.r / p.Ap
    movsd -48(%rbp), %xmm0
    movsd -56(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -64(%rbp)  # alpha
    
    # x += alpha*p
    xor %rsi, %rsi
    mov -8(%rbp), %rcx
    mov -32(%rbp), %r8   # p pointer
    
.upx_loop:
    cmp %rcx, %rsi
    jge .upx_done
    movsd (%r10,%rsi,8), %xmm0
    movsd (%r8,%rsi,8), %xmm1
    movsd -64(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r10,%rsi,8)
    inc %rsi
    jmp .upx_loop
    
.upx_done:
    # r -= alpha*Ap
    xor %rsi, %rsi
    mov -8(%rbp), %rcx
    mov -40(%rbp), %r8   # r pointer
    mov -24(%rbp), %r9   # Ap pointer
    
.urr_loop:
    cmp %rcx, %rsi
    jge .urr_done
    movsd (%r8,%rsi,8), %xmm0
    movsd (%r9,%rsi,8), %xmm1
    movsd -64(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    subsd %xmm1, %xmm0
    movsd %xmm0, (%r8,%rsi,8)
    inc %rsi
    jmp .urr_loop
    
.urr_done:
    # Compute new r.r
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
    mov -40(%rbp), %r8   # r pointer
    mov -8(%rbp), %rcx
    
.rr2_loop:
    cmp %rcx, %rsi
    jge .rr2_done
    movsd (%r8,%rsi,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .rr2_loop
    
.rr2_done:
    movsd %xmm0, -72(%rbp)  # new r.r
    
    # beta = new r.r / old r.r
    movsd -72(%rbp), %xmm0
    movsd -48(%rbp), %xmm1
    divsd %xmm1, %xmm0
    movsd %xmm0, -80(%rbp)  # beta
    
    # p = r + beta*p
    xor %rsi, %rsi
    mov -8(%rbp), %rcx
    mov -40(%rbp), %r8   # r pointer
    mov -32(%rbp), %r9   # p pointer
    
.upp_loop:
    cmp %rcx, %rsi
    jge .upp_done
    movsd (%r8,%rsi,8), %xmm0
    movsd (%r9,%rsi,8), %xmm1
    movsd -80(%rbp), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r9,%rsi,8)
    inc %rsi
    jmp .upp_loop
    
.upp_done:
    inc %r15
    jmp .main_loop
    
.done:
    # Compute final r.r
    xor %rsi, %rsi
    xorpd %xmm0, %xmm0
    mov -40(%rbp), %r8   # r pointer
    mov -8(%rbp), %rcx
    
.final_loop:
    cmp %rcx, %rsi
    jge .final_done
    movsd (%r8,%rsi,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    inc %rsi
    jmp .final_loop
    
.final_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    add $128, %rsp
    pop %rbp
    ret

.section .rodata
.align 8
.const6: .double 6.0
