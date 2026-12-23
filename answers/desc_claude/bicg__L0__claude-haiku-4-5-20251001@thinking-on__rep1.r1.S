.globl bicg
.text
bicg:
    pushq %rbx
    
    # Get r pointer from stack (at 16(%rsp) after push rbx)
    movq 16(%rsp), %r10
    
    # Initialize s[0..m-1] = 0.0
    xorpd %xmm0, %xmm0
    
    testq %rdi, %rdi
    jz .skip_init_s
    
    xorq %rax, %rax
.init_s_loop:
    movsd %xmm0, (%rcx, %rax, 8)
    incq %rax
    cmpq %rdi, %rax
    jl .init_s_loop

.skip_init_s:
    testq %rsi, %rsi
    jz .done
    
    xorq %rbx, %rbx
.row_loop:
    cmpq %rsi, %rbx
    jge .done
    
    # Initialize q[i] = 0.0
    movsd %xmm0, (%r8, %rbx, 8)
    
    # Load r[i]
    movsd (%r10, %rbx, 8), %xmm1
    
    xorq %rax, %rax
.col_loop:
    cmpq %rdi, %rax
    jge .next_row
    
    # Compute A matrix index: i*m + j
    movq %rbx, %r11
    imulq %rdi, %r11
    addq %rax, %r11
    
    # Load A[i*m + j]
    movsd (%rdx, %r11, 8), %xmm2
    
    # Compute r[i] * A[i*m + j]
    movsd %xmm1, %xmm5
    mulsd %xmm2, %xmm5
    
    # Update s[j] += r[i] * A[i*m + j]
    addsd (%rcx, %rax, 8), %xmm5
    movsd %xmm5, (%rcx, %rax, 8)
    
    # Compute A[i*m + j] * p[j]
    movsd (%r9, %rax, 8), %xmm4
    mulsd %xmm2, %xmm4
    
    # Update q[i] += A[i*m + j] * p[j]
    addsd (%r8, %rbx, 8), %xmm4
    movsd %xmm4, (%r8, %rbx, 8)
    
    incq %rax
    jmp .col_loop
    
.next_row:
    incq %rbx
    jmp .row_loop
    
.done:
    popq %rbx
    ret
