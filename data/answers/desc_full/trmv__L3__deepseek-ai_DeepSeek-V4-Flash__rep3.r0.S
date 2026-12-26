    .text
    .globl trmv
    .type trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    push    %rbp
    mov     %rsp, %rbp
    
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    mov     %rdi, %r13          # n
    mov     %rsi, %r14          # L
    mov     %rdx, %r15          # x
    mov     %rcx, %rbx          # y
    
    # Set y to zero
    xor     %rax, %rax
    mov     %r13, %rcx
    mov     %rbx, %rdi
    xor     %esi, %esi
    rep stosq                   # zero out y (n * 8 bytes)
    
    # For each row i
    xor     %r12, %r12          # i = 0
.Lrow_loop:
    cmp     %r13, %r12
    jge     .Ldone
    
    # Process row i: y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulate in ymm0
    
    xor     %r8, %r8            # j = 0
    mov     %r12, %r9           # limit = i (inclusive)
    
    # Compute pointer offsets
    mov     %r12, %rax
    imul    %r13, %rax          # i * n
    lea     (%r14,%rax,8), %r10 # L_row = L + i*n*8
    
    # Main loop - process 4 elements at a time
.Linner_loop_4:
    lea     4(%r8), %rdx
    cmp     %r9, %rdx
    jg      .Linner_loop_remainder
    
    vmovupd (%r10,%r8,8), %ymm1    # L[i][j..j+3]
    vmovupd (%r15,%r8,8), %ymm2    # x[j..j+3]
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    
    add     $4, %r8
    jmp     .Linner_loop_4
    
.Linner_loop_remainder:
    # Handle remaining 0-3 elements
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
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    
.size trmv, .-trmv
