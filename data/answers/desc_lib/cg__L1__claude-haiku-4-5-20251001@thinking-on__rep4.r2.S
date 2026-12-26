.globl cg

.section .rodata
.align 8
.LC_6: .double 6.0

.section .text
.align 16

cg:
    push %rbp
    mov %rsp, %rbp
    sub $80, %rsp
    
    # Save callee-saved registers (at higher negative offsets to avoid local var conflicts)
    mov %rbx, -48(%rbp)
    mov %r12, -56(%rbp)
    mov %r13, -64(%rbp)
    mov %r14, -72(%rbp)
    mov %r15, -80(%rbp)
    
    # Extract arguments
    mov %rdi, %r10           # r10 = nx
    mov %rsi, %r11           # r11 = ny
    mov %rdx, %r12           # r12 = nz
    mov %rcx, %rbx           # rbx = iters
    mov %r8, %r13            # r13 = b
    mov %r9, %r14            # r14 = x
    mov 16(%rbp), %r15       # r15 = work (7th argument on stack)
    
    # Calculate n = nx*ny*nz
    mov %r10, %rax
    imul %r11, %rax
    imul %r12, %rax
    mov %rax, %r9            # r9 = n
    
    # Local storage: -8(rbp)=ny, -16(rbp)=nz, -24(rbp)=rr, -32(rbp)=ny*nz
    mov %r11, -8(%rbp)
    mov %r12, -16(%rbp)
    mov %r11, %rax
    imul %r12, %rax
    mov %rax, -32(%rbp)
    
    # Compute A(x) and store in work[0..n-1]
    xor %rcx, %rcx
.apply_a_loop:
    cmp %r9, %rcx
    jge .apply_a_end
    
    movsd (%r14,%rcx,8), %xmm0
    movsd .LC_6(%rip), %xmm1
    mulsd %xmm0, %xmm1
    
    mov -32(%rbp), %r8
    
    # i-1: rcx >= ny*nz
    mov %rcx, %rax
    cmp %r8, %rax
    jl .skip_i_minus
    mov %rcx, %rax
    sub %r8, %rax
    movsd (%r14,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_i_minus:
    
    # i+1: rcx < n - ny*nz
    mov %r9, %rax
    sub %r8, %rax
    cmp %rax, %rcx
    jge .skip_i_plus
    mov %rcx, %rax
    add %r8, %rax
    movsd (%r14,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_i_plus:
    
    # j-1: (rcx % (ny*nz)) >= nz
    mov %rcx, %rax
    xor %edx, %edx
    mov %r8, %r10
    div %r10
    mov %rdx, %rax
    mov -16(%rbp), %r10
    cmp %r10, %rax
    jl .skip_j_minus
    mov %rcx, %r10
    mov -16(%rbp), %rax
    sub %rax, %r10
    movsd (%r14,%r10,8), %xmm2
    subsd %xmm2, %xmm1
.skip_j_minus:
    
    # j+1: (rcx % (ny*nz)) < ny*nz - nz
    mov -32(%rbp), %r10
    mov -16(%rbp), %rax
    sub %rax, %r10
    cmp %r10, %rax
    jge .skip_j_plus
    mov %rcx, %r10
    mov -16(%rbp), %rax
    add %rax, %r10
    movsd (%r14,%r10,8), %xmm2
    subsd %xmm2, %xmm1
.skip_j_plus:
    
    # k-1: (rcx % nz) > 0
    mov %rcx, %rax
    xor %edx, %edx
    mov -16(%rbp), %r10
    div %r10
    mov %rdx, %rax
    cmp $0, %rax
    je .skip_k_minus
    mov %rcx, %r10
    dec %r10
    movsd (%r14,%r10,8), %xmm2
    subsd %xmm2, %xmm1
.skip_k_minus:
    
    # k+1: (rcx % nz) < nz - 1
    mov -16(%rbp), %r10
    dec %r10
    cmp %r10, %rax
    jge .skip_k_plus
    mov %rcx, %r10
    inc %r10
    movsd (%r14,%r10,8), %xmm2
    subsd %xmm2, %xmm1
.skip_k_plus:
    
    movsd %xmm1, (%r15,%rcx,8)
    inc %rcx
    jmp .apply_a_loop
    
.apply_a_end:
    # r = b - A(x), store in work[n..2n-1]
    xor %rcx, %rcx
.init_r_loop:
    cmp %r9, %rcx
    jge .init_r_end
    
    movsd (%r13,%rcx,8), %xmm0
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    
    # Store in work[n+rcx]
    mov %r9, %rax
    add %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    # Store in work[2n+rcx]
    mov %r9, %rax
    add %r9, %rax
    add %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    inc %rcx
    jmp .init_r_loop
    
.init_r_end:
    # Compute rr = r.r
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.dot_rr_loop:
    cmp %r9, %rcx
    jge .dot_rr_end
    
    mov %r9, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .dot_rr_loop
    
.dot_rr_end:
    movsd %xmm0, -24(%rbp)
    
    # CG iteration loop
    xor %r8, %r8
.cg_loop:
    cmp %rbx, %r8
    jge .cg_loop_end
    
    # Compute q = A(p), store in work[0..n-1]
    xor %rcx, %rcx
.apply_a_p_loop:
    cmp %r9, %rcx
    jge .apply_a_p_end
    
    mov %r9, %rax
    add %r9, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm0
    movsd .LC_6(%rip), %xmm1
    mulsd %xmm0, %xmm1
    
    mov -32(%rbp), %r10
    
    # i-1
    mov %rcx, %rax
    cmp %r10, %rax
    jl .skip_p_i_minus
    mov %rcx, %rax
    sub %r10, %rax
    mov %r9, %rax
    add %r9, %rax
    add %rcx, %rax
    sub -32(%rbp), %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_i_minus:
    
    # i+1
    mov %r9, %rax
    sub -32(%rbp), %rax
    cmp %rax, %rcx
    jge .skip_p_i_plus
    mov %rcx, %rax
    add -32(%rbp), %rax
    mov %r9, %rax
    add %r9, %rax
    add %rcx, %rax
    add -32(%rbp), %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_i_plus:
    
    # j-1
    mov %rcx, %rax
    xor %edx, %edx
    mov -32(%rbp), %r10
    div %r10
    mov %rdx, %rax
    mov -16(%rbp), %r10
    cmp %r10, %rax
    jl .skip_p_j_minus
    mov %rcx, %r10
    mov -16(%rbp), %rax
    sub %rax, %r10
    mov %r9, %rax
    add %r9, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_j_minus:
    
    # j+1
    mov -32(%rbp), %r10
    mov -16(%rbp), %rax
    sub %rax, %r10
    cmp %r10, %rax
    jge .skip_p_j_plus
    mov %rcx, %r10
    mov -16(%rbp), %rax
    add %rax, %r10
    mov %r9, %rax
    add %r9, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_j_plus:
    
    # k-1
    mov %rcx, %rax
    xor %edx, %edx
    mov -16(%rbp), %r10
    div %r10
    mov %rdx, %rax
    cmp $0, %rax
    je .skip_p_k_minus
    mov %rcx, %r10
    dec %r10
    mov %r9, %rax
    add %r9, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_k_minus:
    
    # k+1
    mov -16(%rbp), %r10
    dec %r10
    cmp %r10, %rax
    jge .skip_p_k_plus
    mov %rcx, %r10
    inc %r10
    mov %r9, %rax
    add %r9, %rax
    add %r10, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_k_plus:
    
    movsd %xmm1, (%r15,%rcx,8)
    inc %rcx
    jmp .apply_a_p_loop
    
.apply_a_p_end:
    # Compute p.q
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.dot_pq_loop:
    cmp %r9, %rcx
    jge .dot_pq_end
    
    mov %r9, %rax
    add %r9, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1
    movsd (%r15,%rcx,8), %xmm2
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .dot_pq_loop
    
.dot_pq_end:
    movsd -24(%rbp), %xmm1
    divsd %xmm0, %xmm1
    movsd %xmm1, -40(%rbp)
    
    # x += alpha*p, r -= alpha*q
    xor %rcx, %rcx
.update_loop:
    cmp %r9, %rcx
    jge .update_end
    
    movsd -40(%rbp), %xmm1
    mov %r9, %rax
    add %r9, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm0
    mulsd %xmm1, %xmm0
    addsd (%r14,%rcx,8), %xmm0
    movsd %xmm0, (%r14,%rcx,8)
    
    movsd -40(%rbp), %xmm1
    movsd (%r15,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    mov %r9, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm0, %xmm2
    movsd %xmm2, (%r15,%rax,8)
    
    inc %rcx
    jmp .update_loop
    
.update_end:
    # rr_new = r.r
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.dot_rr_new_loop:
    cmp %r9, %rcx
    jge .dot_rr_new_end
    
    mov %r9, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1
    mulsd %xmm1, %xmm1
    addsd %xmm1, %xmm0
    
    inc %rcx
    jmp .dot_rr_new_loop
    
.dot_rr_new_end:
    movsd -24(%rbp), %xmm1
    movsd %xmm0, -24(%rbp)
    divsd %xmm1, %xmm0
    
    # p = r + beta*p
    xor %rcx, %rcx
.update_p_loop:
    cmp %r9, %rcx
    jge .update_p_end
    
    mov %r9, %rax
    add %r9, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    mov %r9, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    mov %r9, %rax
    add %r9, %rax
    add %rcx, %rax
    movsd %xmm2, (%r15,%rax,8)
    
    inc %rcx
    jmp .update_p_loop
    
.update_p_end:
    
    inc %r8
    jmp .cg_loop
    
.cg_loop_end:
    movsd -24(%rbp), %xmm0
    
    # Restore callee-saved registers
    mov -48(%rbp), %rbx
    mov -56(%rbp), %r12
    mov -64(%rbp), %r13
    mov -72(%rbp), %r14
    mov -80(%rbp), %r15
    
    leave
    ret
