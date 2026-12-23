.globl trmv
.text

trmv:
    # System V calling convention:
    # rdi = n, rsi = L, rdx = x, rcx = y
    
    push %rbp
    mov %rsp, %rbp
    
    # Save registers
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # r8 = n, r9 = L, r10 = x, r11 = y
    mov %rdi, %r8
    mov %rsi, %r9
    mov %rdx, %r10
    mov %rcx, %r11
    
    # Output is zero-initialized
    xorps %xmm0, %xmm0
    mov %r8, %rax
    imul $8, %rax, %rax
    xor %r12, %r12
zero_loop:
    cmp %r12, %r8
    je zero_done
    movsd %xmm0, (%r11, %r12, 8)
    inc %r12
    jmp zero_loop
zero_done:
    
    # Outer loop: i from 0 to n-1
    xor %r12, %r12          # i = 0
outer_loop:
    cmp %r8, %r12
    jge done
    
    # Inner loop: j from 0 to i
    xor %r13, %r13          # j = 0
    # Accumulate in xmm1 for this row
    xorps %xmm1, %xmm1
    
inner_loop:
    cmp %r12, %r13
    jg inner_done
    
    # Load L[i*n + j]
    mov %r12, %rax
    imul %r8, %rax
    add %r13, %rax
    movsd (%r9, %rax, 8), %xmm2
    
    # Load x[j]
    movsd (%r10, %r13, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %r13
    jmp inner_loop
    
inner_done:
    # Store result to y[i]
    movsd %xmm1, (%r11, %r12, 8)
    
    inc %r12
    jmp outer_loop
    
done:
    # Restore registers
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
