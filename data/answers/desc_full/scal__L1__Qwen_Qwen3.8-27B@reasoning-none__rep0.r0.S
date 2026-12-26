    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    
    mov     %rdi, %rbx    # rbx = n
    mov     %rsi, %r12    # r12 = x pointer
    
    # Broadcast a to both elements of xmm0
    # xmm0 currently has a in low 64 bits
    unpcklpd %xmm0, %xmm0  # now xmm0 = [a, a]
    movapd   %xmm0, %xmm1  # save broadcast a in xmm1
    
    # Main loop: process 2 elements at a time
    cmp     $2, %rbx
    jl      .Lhandle_tail
    
.Lmain_loop:
    # Load two doubles from r12
    movlpd   (%r12), %xmm0
    # Multiply element-wise by a (xmm1)
    mulpd    %xmm1, %xmm0
    # Store back
    movlpd   %xmm0, (%r12)
    # Advance
    add      $16, %r12
    sub      $2, %rbx
    # Check if we can continue
    cmp      $2, %rbx
    jge      .Lmain_loop
    
.Lhandle_tail:
    # If rbx == 1, process one more element
    test     %rbx, %rbx
    jz       .Lcleanup
    
    # Load one double
    movsd    (%r12), %xmm0
    mulsd    %xmm1, %xmm0
    movsd    %xmm0, (%r12)
    
.Lcleanup:
    pop      %r12
    pop      %rbx
    pop      %rbp
    ret

    .size scal, .-scal
