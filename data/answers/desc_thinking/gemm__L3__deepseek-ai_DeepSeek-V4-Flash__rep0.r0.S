.globl gemm
.text

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# Arguments:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B

gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp
    
    mov     %rdi, %r10          # r10 = ni
    mov     %rsi, %r11          # r11 = nj
    mov     %rdx, %r12          # r12 = nk
    
    # Save alpha and beta
    movsd   %xmm0, %xmm14      # alpha
    movsd   %xmm1, %xmm15      # beta
    
    # Initialize pointers and loop counters
    xor     %r13, %r13          # i loop counter = 0
i_loop:
    cmp     %r10, %r13
    jge     end_i_loop
    
    xor     %r14, %r14          # j loop counter = 0
j_loop:
    cmp     %r11, %r14
    jge     end_j_loop
    
    # Compute address of C[i][j] = C + (i*nj + j)
    mov     %r13, %rax
    imul    %r11, %rax
    add     %r14, %rax
    shl     $3, %rax
    lea     (%rcx,%rax), %r15   # r15 = &C[i][j]
    
    # Load C[i][j]
    movsd   (%r15), %xmm0
    # Scale by beta
    mulsd   %xmm15, %xmm0
    
    # Initialize sum = 0
    xorpd   %xmm1, %xmm1
    
    # k loop
    xor     %rbx, %rbx          # k counter = 0
k_loop:
    cmp     %r12, %rbx
    jge     end_k_loop
    
    # A[i][k] = A + (i*nk + k)
    mov     %r13, %rax
    imul    %r12, %rax
    add     %rbx, %rax
    shl     $3, %rax
    lea     (%r8,%rax), %rsi    # rsi = &A[i][k]
    
    # B[k][j] = B + (k*nj + j)
    mov     %rbx, %rax
    imul    %r11, %rax
    add     %r14, %rax
    shl     $3, %rax
    lea     (%r9,%rax), %rdi    # rdi = &B[k][j]
    
    # Load A[i][k] and B[k][j]
    movsd   (%rsi), %xmm2       # a_val
    movsd   (%rdi), %xmm3       # b_val
    
    # Multiply and accumulate
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1
    
    inc     %rbx
    jmp     k_loop
    
end_k_loop:
    # Scale sum by alpha
    mulsd   %xmm14, %xmm1
    
    # Add to C[i][j]
    addsd   %xmm1, %xmm0
    
    # Store result
    movsd   %xmm0, (%r15)
    
    inc     %r14
    jmp     j_loop
    
end_j_loop:
    inc     %r13
    jmp     i_loop
    
end_i_loop:
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
