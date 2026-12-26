.globl gemm

gemm:
    # rdi = ni, rsi = nj, rdx = nk
    # rcx = alpha (double), xmm0 = alpha
    # r8 = beta (double), xmm1 = beta
    # r9 = C, rax = A, rbx = B
    
    # Arguments on stack or registers (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # r9 = C, rax = A, rbx = B
    # Wait, let me check the calling convention again.
    # First 6 integer args: rdi, rsi, rdx, rcx, r8, r9
    # First 8 float args: xmm0-xmm7
    
    # ni=rdi, nj=rsi, nk=rdx, alpha=xmm0, beta=xmm1, C=rcx, A=r8, B=r9
    
    # Actually checking System V x86-64 calling convention:
    # Integer arguments: rdi, rsi, rdx, rcx, r8, r9
    # So: ni(rdi), nj(rsi), nk(rdx), alpha(rcx as double*?), beta(r8 as double*?), 
    #     C(r9), A(stack), B(stack)
    
    # Wait - alpha and beta are doubles (not pointers). They come in xmm0, xmm1
    # C, A, B are pointers in rcx, r8, r9
    
    # Let me reconsider: 8 arguments
    # 1. ni (long) -> rdi
    # 2. nj (long) -> rsi  
    # 3. nk (long) -> rdx
    # 4. alpha (double) -> xmm0
    # 5. beta (double) -> xmm1
    # 6. C (double*) -> rcx
    # 7. A (double*) -> r8
    # 8. B (double*) -> r9
    
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Arguments:
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    test    %rdi, %rdi
    jle     .Ldone
    test    %rsi, %rsi
    jle     .Ldone
    test    %rdx, %rdx
    jle     .Ldone
    
    mov     %rdi, %r10        # r10 = ni
    mov     %rsi, %r11        # r11 = nj
    mov     %rdx, %r12        # r12 = nk
    mov     %rcx, %r13        # r13 = C
    mov     %r8, %r14         # r14 = A
    mov     %r9, %r15         # r15 = B
    
    movsd   %xmm0, -8(%rbp)   # save alpha
    movsd   %xmm1, -16(%rbp)  # save beta
    
    xor     %r8, %r8          # i = 0
    
.Li_loop:
    cmp     %r10, %r8
    jge     .Ldone
    
    xor     %r9, %r9          # j = 0
    
.Lj_loop:
    cmp     %r11, %r9
    jge     .Li_next
    
    # Compute C[i*nj + j] = alpha * sum(A[i*nk+k] * B[k*nj+j]) + beta * C[i*nj+j]
    
    xorpd   %xmm2, %xmm2      # sum = 0
    xor     %rax, %rax        # k = 0
    
.Lk_loop:
    cmp     %r12, %rax
    jge     .Lk_done
    
    # A[i*nk + k]
    mov     %r8, %rbx
    imul    %r12, %rbx
    add     %rax, %rbx
    shl     $3, %rbx
    movsd   (%r14, %rbx), %xmm3
    
    # B[k*nj + j]
    mov     %rax, %rbx
    imul    %r11, %rbx
    add     %r9, %rbx
    shl     $3, %rbx
    movsd   (%r15, %rbx), %xmm4
    
    mulsd   %xmm4, %xmm3
    addsd   %xmm3, %xmm2
    
    inc     %rax
    jmp     .Lk_loop
    
.Lk_done:
    # C[i*nj + j] index
    mov     %r8, %rax
    imul    %r11, %rax
    add     %r9, %rax
    shl     $3, %rax
    
    # alpha * sum
    movsd   -8(%rbp), %xmm0
    mulsd   %xmm0, %xmm2
    
    # beta * C[i*nj + j]
    movsd   (%r13, %rax), %xmm3
    movsd   -16(%rbp), %xmm1
    mulsd   %xmm1, %xmm3
    
    # alpha*sum + beta*C[i*nj+j]
    addsd   %xmm3, %xmm2
    
    # Store result
    movsd   %xmm2, (%r13, %rax)
    
    inc     %r9
    jmp     .Lj_loop
    
.Li_next:
    inc     %r8
    jmp     .Li_loop
    
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
