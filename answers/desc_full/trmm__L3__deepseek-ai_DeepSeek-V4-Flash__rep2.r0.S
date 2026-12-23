    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Arguments:
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha (in low double)
    #   rdx = A pointer
    #   rcx = B pointer
    
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    
    # Save alpha to stack (as double)
    subq    $8, %rsp
    movsd   %xmm0, (%rsp)
    
    # Compute constants
    mov     %rdi, %r8          # m
    mov     %rsi, %r9          # n
    shl     $3, %r8            # m * 8 (bytes per row of B)
    shl     $3, %r9            # n * 8 (bytes per element of B)
    
    # Loop over columns of B (for i = 0 to m)
    xor     %r10, %r10         # i = 0
outer_loop:
    cmp     %rdi, %r10
    jge     .Lend_outer
    
    # Compute row i of B
    # For j = 0 to n
    xor     %r11, %r11         # j = 0
inner_loop:
    cmp     %rsi, %r11
    jge     .Lend_inner
    
    # Compute sum = sum_{k=i}^{m-1} A[k][i] * B[k][j]
    # But since A is unit lower triangular, A[i][i]=1, and for k<i entries ignored
    # So we start from k=i
    
    mov     %r10, %r12         # k = i
    xorpd   %xmm1, %xmm1       # sum = 0.0
    
    # Load alpha for scaling
    movsd   (%rsp), %xmm2      # alpha
    
    # First handle diagonal (k == i) => A[i][i] = 1
    # Load B[i][j]
    mov     %r10, %rax
    imul    %rsi, %rax
    add     %r11, %rax
    shl     $3, %rax           # byte offset
    movsd   (%rcx, %rax), %xmm3
    addsd   %xmm3, %xmm1       # sum += B[i][j]
    
    # Now for k = i+1 to m-1
    lea     1(%r10), %r12      # k = i+1
scalar_loop:
    cmp     %rdi, %r12
    jge     .Lend_scalar_loop
    
    # Load A[k][i] (since lower triangular, offset = k*m + i)
    mov     %r12, %rax
    imul    %rdi, %rax         # k*m
    add     %r10, %rax         # + i
    shl     $3, %rax
    movsd   (%rdx, %rax), %xmm4       # A[k][i]
    
    # Load B[k][j]
    mov     %r12, %rax
    imul    %rsi, %rax
    add     %r11, %rax
    shl     $3, %rax
    movsd   (%rcx, %rax), %xmm5       # B[k][j]
    
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm1       # sum += A[k][i]*B[k][j]
    
    inc     %r12
    jmp     scalar_loop
    
.Lend_scalar_loop:
    # scale sum by alpha and store to B[i][j]
    mulsd   %xmm2, %xmm1
    mov     %r10, %rax
    imul    %rsi, %rax
    add     %r11, %rax
    shl     $3, %rax
    movsd   %xmm1, (%rcx, %rax)
    
    inc     %r11
    jmp     inner_loop
    
.Lend_inner:
    inc     %r10
    jmp     outer_loop
    
.Lend_outer:
    # Restore stack and registers
    addq    $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size trmm, .-trmm
