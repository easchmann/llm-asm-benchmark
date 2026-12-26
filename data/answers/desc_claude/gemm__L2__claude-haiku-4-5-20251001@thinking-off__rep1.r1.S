.globl gemm

gemm:
    # Arguments (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B
    
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp        # Allocate space for alpha and beta
    
    # Save arguments in preserved registers
    mov     %rdi, %r10        # r10 = ni
    mov     %rsi, %r11        # r11 = nj
    mov     %rdx, %r12        # r12 = nk
    mov     %rcx, %r13        # r13 = C
    mov     %r8, %r14         # r14 = A
    mov     %r9, %r15         # r15 = B
    
    # Save alpha and beta on stack
    movsd   %xmm0, -8(%rbp)   # save alpha
    movsd   %xmm1, -16(%rbp)  # save beta
    
    test    %r10, %r10
    jle     .Ldone
    test    %r11, %r11
    jle     .Ldone
    test    %r12, %r12
    jle     .Ldone
    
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
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
