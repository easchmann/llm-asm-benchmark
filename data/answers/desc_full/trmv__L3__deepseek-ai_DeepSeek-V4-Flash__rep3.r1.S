    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    push    %rbp
    mov     %rsp, %rbp
    
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    mov     %rdi, %r13          # n
    mov     %rsi, %r14          # L
    mov     %rdx, %r15          # x
    mov     %rcx, %rbx          # y
    
    # For each row i
    xor     %r12, %r12          # i = 0
.Lrow_loop:
    cmp     %r13, %r12
    jge     .Ldone
    
    # Process row i: y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    vxorpd  %xmm0, %xmm0, %xmm0    # scalar accumulator
    
    xor     %r8, %r8            # j = 0
    # limit = i (inclusive) stored in r9
    mov     %r12, %r9           
    
    # Compute L_row pointer
    mov     %r12, %rax
    imul    %r13, %rax          # i * n
    lea     (%r14,%rax,8), %r10 # L_row = L + i*n*8
    
    # Process 4 elements at a time
.Linner_loop_4:
    lea     4(%r8), %rdx
    cmp     %r9, %rdx
    jg      .Linner_loop_remainder
    
    vmovupd (%r10,%r8,8), %ymm1    # L[i][j..j+3]
    vmovupd (%r15,%r8,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3
    # reduce ymm3 into xmm0: add all 4 doubles
    vhaddpd %ymm3, %ymm3, %ymm3
    vperm2f128 $1, %ymm3, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    add     $4, %r8
    jmp     .Linner_loop_4
    
.Linner_loop_remainder:
    cmp     %r9, %r8
    jg      .Lstore_result
    
    vmovsd  (%r10,%r8,8), %xmm1    # load single L[i][j]
    vmovsd  (%r15,%r8,8), %xmm2    # load single x[j]
    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    inc     %r8
    jmp     .Linner_loop_remainder
    
.Lstore_result:
    # Store the accumulated y[i]
    vmovsd  %xmm0, (%rbx,%r12,8)
    
    inc     %r12
    jmp     .Lrow_loop
    
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    
.size trmv, .-trmv
