.text
.globl mm2

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta, 
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Arguments (System V AMD64 ABI):
# rdi = ni
# rsi = nj
# rdx = nk
# rcx = nl
# xmm0 = alpha
# xmm1 = beta
# r8 = tmp
# r9 = A
# r10 = B
# r11 = C
# [rsp+8] = D (passed on stack)

mm2:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $48, %rsp
    
    # Save all arguments properly
    mov %rdi, %r13         # ni
    mov %rsi, %r14         # nj
    mov %rdx, %r15         # nk
    mov %rcx, -24(%rbp)    # nl (save on stack)
    mov %r8, -32(%rbp)     # tmp
    mov %r9, -40(%rbp)     # A
    mov %r10, -48(%rbp)    # B
    mov %r11, -56(%rbp)    # C (need more space)
    
    # Adjust stack for more locals
    sub $8, %rsp
    mov 16(%rbp), %r12     # D (from caller's stack)
    
    movsd %xmm0, -8(%rbp)  # alpha
    movsd %xmm1, -16(%rbp) # beta
    
    # Step 1: tmp = alpha * A * B
    xor %rbx, %rbx         # i = 0
    
.loop_i_1:
    cmp %r13, %rbx
    jge .phase2
    
    xor %r8, %r8           # j = 0
    
.loop_j_1:
    cmp %r14, %r8
    jge .next_i_1
    
    xorpd %xmm2, %xmm2    # sum = 0
    xor %r9, %r9          # k = 0
    
.loop_k_1:
    cmp %r15, %r9
    jge .end_k_1
    
    # A[i*nk + k]
    mov %rbx, %rax
    imul %r15, %rax
    add %r9, %rax
    mov -40(%rbp), %r10
    movsd (%r10,%rax,8), %xmm3
    
    # B[k*nj + j]
    mov %r9, %rax
    imul %r14, %rax
    add %r8, %rax
    mov -48(%rbp), %r10
    movsd (%r10,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r9
    jmp .loop_k_1
    
.end_k_1:
    movsd -8(%rbp), %xmm3
    mulsd %xmm3, %xmm2
    
    mov %rbx, %rax
    imul %r14, %rax
    add %r8, %rax
    mov -32(%rbp), %r10
    movsd %xmm2, (%r10,%rax,8)
    
    inc %r8
    jmp .loop_j_1
    
.next_i_1:
    inc %rbx
    jmp .loop_i_1
    
.phase2:
    # Step 2: D = tmp * C + beta * D
    xor %rbx, %rbx         # i = 0
    
.loop_i_2:
    cmp %r13, %rbx
    jge .done
    
    xor %r8, %r8           # l = 0
    mov -24(%rbp), %r9     # nl
    
.loop_l_2:
    cmp %r9, %r8
    jge .next_i_2
    
    xorpd %xmm2, %xmm2    # sum = 0
    xor %r10, %r10        # j = 0
    
.loop_j_2:
    cmp %r14, %r10
    jge .end_j_2
    
    # tmp[i*nj + j]
    mov %rbx, %rax
    imul %r14, %rax
    add %r10, %rax
    mov -32(%rbp), %r11
    movsd (%r11,%rax,8), %xmm3
    
    # C[j*nl + l]
    mov %r10, %rax
    imul %r9, %rax
    add %r8, %rax
    mov -56(%rbp), %r11
    movsd (%r11,%rax,8), %xmm4
    
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    
    inc %r10
    jmp .loop_j_2
    
.end_j_2:
    # D[i*nl + l] = sum + beta * D[i*nl + l]
    mov %rbx, %rax
    imul %r9, %rax
    add %r8, %rax
    
    movsd (%r12,%rax,8), %xmm3
    movsd -16(%rbp), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, (%r12,%rax,8)
    
    inc %r8
    jmp .loop_l_2
    
.next_i_2:
    inc %rbx
    jmp .loop_i_2
    
.done:
    add $56, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
