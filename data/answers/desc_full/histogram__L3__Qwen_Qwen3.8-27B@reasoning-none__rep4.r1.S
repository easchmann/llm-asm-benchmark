    .text
    .globl histogram
    .type histogram, @function

histogram:
    # System V calling convention:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    # Save callee-saved registers we will use
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # r12 = hist
    # r13 = nbins
    # r14 = n
    # r15 = data
    mov     %rcx, %r12
    mov     %rdx, %r13
    mov     %rdi, %r14
    mov     %rsi, %r15

    # Zero out hist[0..nbins-1]
    # Each element is 8 bytes. Use 32-byte (4 long) SSE stores where possible.
    # Simple approach: zero 8 bytes at a time, or use 32-byte chunks.
    # Let's zero 32 bytes at a time using xmm.
    
    # We'll use a simple loop zeroing 8 bytes at a time for correctness and simplicity.
    # For better performance, we could unroll, but correctness first.
    
    xor     %eax, %eax           # zero out rax
    lea     (%r12), %rbx         # rbx = hist pointer
    mov     %r13, %rcx           # rcx = remaining elements to zero

.Lzero_loop:
    test    %rcx, %rcx
    jle     .Lzero_done
    movq    %rax, (%rbx)
    addq    $8, %rbx
    decq    %rcx
    jmp     .Lzero_loop

.Lzero_done:
    # Now count occurrences
    # For each value in data[0..n-1], do hist[value]++
    
    mov     %r14, %rdi           # rdi = n
    lea     (%r15), %rsi         # rsi = data pointer

.Lcount_loop:
    test    %rdi, %rdi
    jle     .Lcount_done
    
    # Load data value
    movq    (%rsi), %rax
    # Increment hist[rax]
    # Address = r12 + rax*8
    leaq    (%r12,%rax,8), %rdx
    # Load current value, add 1, store
    movq    (%rdx), %rax
    incq    %rax
    movq    %rax, (%rdx)
    
    # Advance
    addq    $8, %rsi
    decq    %rdi
    jmp     .Lcount_loop

.Lcount_done:
    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size histogram, .-histogram
