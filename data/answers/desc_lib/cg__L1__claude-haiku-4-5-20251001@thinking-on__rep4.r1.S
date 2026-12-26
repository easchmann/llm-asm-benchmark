.globl cg

.section .rodata
.align 8
.LC_6: .double 6.0

.section .text
.align 16

cg:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $40, %rsp
    
    # Calculate n = nx*ny*nz
    mov %rdi, %rax
    imul %rsi, %rax
    imul %rdx, %rax
    mov %rax, %r12     # r12 = n
    
    # Save arguments
    mov %r9, %r13      # r13 = x
    mov %r8, %r14      # r14 = b
    mov 56(%rsp), %r15 # r15 = work
    mov %rcx, %rbx     # rbx = iters
    
    # Local storage: -8(rbp)=ny, -16(rbp)=nz, -24(rbp)=rr, -32(rbp)=ny*nz
    mov %rsi, -8(%rbp)
    mov %rdx, -16(%rbp)
    mov %rsi, %rax
    imul %rdx, %rax
    mov %rax, -32(%rbp)
    
    # Compute A(x) and store in work[0..n-1]
    xor %rcx, %rcx
.apply_a_loop:
    cmp %r12, %rcx
    jge .apply_a_end
    
    movsd (%r13,%rcx,8), %xmm0
    movsd .LC_6(%rip), %xmm1
    mulsd %xmm0, %xmm1
    
    mov -32(%rbp), %r10
    
    # i-1: rcx >= ny*nz
    mov %rcx, %r8
    cmp %r10, %r8
    jl .skip_i_minus
    mov %rcx, %r8
    sub %r10, %r8
    movsd (%r13,%r8,8), %xmm2
    subsd %xmm2, %xmm1
.skip_i_minus:
    
    # i+1: rcx < n - ny*nz
    mov %r12, %r8
    sub %r10, %r8
    cmp %r8, %rcx
    jge .skip_i_plus
    mov %rcx, %r8
    add %r10, %r8
    movsd (%r13,%r8,8), %xmm2
    subsd %xmm2, %xmm1
.skip_i_plus:
    
    # j-1: (rcx % (ny*nz)) >= nz
    mov %rcx, %rax
    xor %edx, %edx
    mov %r10, %r8
    div %r8
    mov %rdx, %r9
    mov -16(%rbp), %r8
    cmp %r8, %r9
    jl .skip_j_minus
    mov %rcx, %r8
    mov -16(%rbp), %r11
    sub %r11, %r8
    movsd (%r13,%r8,8), %xmm2
    subsd %xmm2, %xmm1
.skip_j_minus:
    
    # j+1: (rcx % (ny*nz)) < ny*nz - nz
    mov %r10, %r8
    mov -16(%rbp), %r11
    sub %r11, %r8
    cmp %r8, %r9
    jge .skip_j_plus
    mov %rcx, %r8
    mov -16(%rbp), %r11
    add %r11, %r8
    movsd (%r13,%r8,8), %xmm2
    subsd %xmm2, %xmm1
.skip_j_plus:
    
    # k-1: (rcx % nz) > 0
    mov %rcx, %rax
    xor %edx, %edx
    mov -16(%rbp), %r8
    div %r8
    mov %rdx, %r9
    cmp $0, %r9
    je .skip_k_minus
    mov %rcx, %r8
    dec %r8
    movsd (%r13,%r8,8), %xmm2
    subsd %xmm2, %xmm1
.skip_k_minus:
    
    # k+1: (rcx % nz) < nz - 1
    mov -16(%rbp), %r8
    dec %r8
    cmp %r8, %r9
    jge .skip_k_plus
    mov %rcx, %r8
    inc %r8
    movsd (%r13,%r8,8), %xmm2
    subsd %xmm2, %xmm1
.skip_k_plus:
    
    movsd %xmm1, (%r15,%rcx,8)
    inc %rcx
    jmp .apply_a_loop
    
.apply_a_end:
    # r = b - A(x), store in work[n..2n-1] and work[2n..3n-1]
    xor %rcx, %rcx
.init_r_loop:
    cmp %r12, %rcx
    jge .init_r_end
    
    movsd (%r14,%rcx,8), %xmm0
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm0
    
    # Store in work[n+rcx]
    mov %r12, %rax
    add %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    # Store in work[2n+rcx]
    mov %r12, %rax
    add %r12, %rax
    add %rcx, %rax
    movsd %xmm0, (%r15,%rax,8)
    
    inc %rcx
    jmp .init_r_loop
    
.init_r_end:
    # Compute rr = r.r
    xor %rcx, %rcx
    xorpd %xmm0, %xmm0
.dot_rr_loop:
    cmp %r12, %rcx
    jge .dot_rr_end
    
    mov %r12, %rax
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
    cmp %r12, %rcx
    jge .apply_a_p_end
    
    mov %r12, %rax
    add %r12, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm0
    movsd .LC_6(%rip), %xmm1
    mulsd %xmm0, %xmm1
    
    mov -32(%rbp), %r10
    
    # i-1
    mov %rcx, %r8
    cmp %r10, %r8
    jl .skip_p_i_minus
    mov %rcx, %r8
    sub %r10, %r8
    mov %r12, %rax
    add %r12, %rax
    add %r8, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_i_minus:
    
    # i+1
    mov %r12, %r8
    sub %r10, %r8
    cmp %r8, %rcx
    jge .skip_p_i_plus
    mov %rcx, %r8
    add %r10, %r8
    mov %r12, %rax
    add %r12, %rax
    add %r8, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_i_plus:
    
    # j-1
    mov %rcx, %rax
    xor %edx, %edx
    mov %r10, %r8
    div %r8
    mov %rdx, %r9
    mov -16(%rbp), %r8
    cmp %r8, %r9
    jl .skip_p_j_minus
    mov %rcx, %r8
    mov -16(%rbp), %r11
    sub %r11, %r8
    mov %r12, %rax
    add %r12, %rax
    add %r8, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_j_minus:
    
    # j+1
    mov %r10, %r8
    mov -16(%rbp), %r11
    sub %r11, %r8
    cmp %r8, %r9
    jge .skip_p_j_plus
    mov %rcx, %r8
    mov -16(%rbp), %r11
    add %r11, %r8
    mov %r12, %rax
    add %r12, %rax
    add %r8, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_j_plus:
    
    # k-1
    mov %rcx, %rax
    xor %edx, %edx
    mov -16(%rbp), %r8
    div %r8
    mov %rdx, %r9
    cmp $0, %r9
    je .skip_p_k_minus
    mov %rcx, %r8
    dec %r8
    mov %r12, %rax
    add %r12, %rax
    add %r8, %rax
    movsd (%r15,%rax,8), %xmm2
    subsd %xmm2, %xmm1
.skip_p_k_minus:
    
    # k+1
    mov -16(%rbp), %r8
    dec %r8
    cmp %r8, %r9
    jge .skip_p_k_plus
    mov %rcx, %r8
    inc %r8
    mov %r12, %rax
    add %r12, %rax
    add %r8, %rax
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
    cmp %r12, %rcx
    jge .dot_pq_end
    
    mov %r12, %rax
    add %r12, %rax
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
    movsd %xmm1, -8(%rbp)
    
    # x += alpha*p, r -= alpha*q
    xor %rcx, %rcx
.update_loop:
    cmp %r12, %rcx
    jge .update_end
    
    movsd -8(%rbp), %xmm1
    mov %r12, %rax
    add %r12, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm0
    mulsd %xmm1, %xmm0
    addsd (%r13,%rcx,8), %xmm0
    movsd %xmm0, (%r13,%rcx,8)
    
    movsd -8(%rbp), %xmm1
    movsd (%r15,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0
    mov %r12, %rax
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
    cmp %r12, %rcx
    jge .dot_rr_new_end
    
    mov %r12, %rax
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
    cmp %r12, %rcx
    jge .update_p_end
    
    mov %r12, %rax
    add %r12, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm1
    mulsd %xmm0, %xmm1
    mov %r12, %rax
    add %rcx, %rax
    movsd (%r15,%rax,8), %xmm2
    addsd %xmm1, %xmm2
    mov %r12, %rax
    add %r12, %rax
    add %rcx, %rax
    movsd %xmm2, (%r15,%rax,8)
    
    inc %rcx
    jmp .update_p_loop
    
.update_p_end:
    
    inc %r8
    jmp .cg_loop
    
.cg_loop_end:
    movsd -24(%rbp), %xmm0
    
    add $40, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
