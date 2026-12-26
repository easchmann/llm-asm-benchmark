.globl atax

.section .text
atax:
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = x
    # r8  = y
    # r9  = tmp
    
    # Save callee-saved registers
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Handle edge case: n <= 0
    cmp $0, %rsi
    jle .Ldone
    
    # r12 = m, r13 = n, r14 = A, r15 = x
    # rbx = y, r10 = tmp
    mov %rdi, %r12
    mov %rsi, %r13
    mov %rdx, %r14
    mov %rcx, %r15
    mov %r8, %rbx
    mov %r9, %r10
    
    # Initialize y to 0.0
    # Loop: for (long j = 0; j < n; j++) y[j] = 0.0;
    xor %rax, %rax
    mov $0, %rcx
    movsd .Lzero(%rip), %xmm0
    
.Linit_y_loop:
    cmp %r13, %rcx
    jge .Linit_y_done
    movsd %xmm0, (%rbx, %rcx, 8)
    inc %rcx
    jmp .Linit_y_loop
    
.Linit_y_done:
    # Main loop: for (long i = 0; i < m; i++)
    xor %r11, %r11          # i = 0
    
.Lmain_loop:
    cmp %r12, %r11
    jge .Lmain_loop_done
    
    # tmp[i] = 0.0
    movsd .Lzero(%rip), %xmm0
    movsd %xmm0, (%r10, %r11, 8)
    
    # Inner loop 1: for (long j = 0; j < n; j++)
    #   tmp[i] += A[i * n + j] * x[j];
    movsd .Lzero(%rip), %xmm1  # accumulator for tmp[i]
    xor %rax, %rax              # j = 0
    
    # Calculate A[i*n + j] offset base
    mov %r11, %rcx
    imul %r13, %rcx             # rcx = i * n
    
.Linner_loop1:
    cmp %r13, %rax
    jge .Linner_loop1_done
    
    # Load A[i*n + j]
    mov %rcx, %rdx
    add %rax, %rdx              # rdx = i*n + j
    movsd (%r14, %rdx, 8), %xmm2
    
    # Load x[j]
    movsd (%r15, %rax, 8), %xmm3
    
    # Multiply and accumulate
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm1
    
    inc %rax
    jmp .Linner_loop1
    
.Linner_loop1_done:
    # Store tmp[i]
    movsd %xmm1, (%r10, %r11, 8)
    
    # Inner loop 2: for (long j = 0; j < n; j++)
    #   y[j] += A[i * n + j] * tmp[i];
    xor %rax, %rax              # j = 0
    
    # Prepare tmp[i] value
    movsd (%r10, %r11, 8), %xmm1
    
    # Calculate A[i*n + j] offset base
    mov %r11, %rcx
    imul %r13, %rcx             # rcx = i * n
    
.Linner_loop2:
    cmp %r13, %rax
    jge .Linner_loop2_done
    
    # Load A[i*n + j]
    mov %rcx, %rdx
    add %rax, %rdx              # rdx = i*n + j
    movsd (%r14, %rdx, 8), %xmm2
    
    # Multiply by tmp[i]
    mulsd %xmm1, %xmm2
    
    # Load y[j] and add
    movsd (%rbx, %rax, 8), %xmm3
    addsd %xmm2, %xmm3
    
    # Store y[j]
    movsd %xmm3, (%rbx, %rax, 8)
    
    inc %rax
    jmp .Linner_loop2
    
.Linner_loop2_done:
    inc %r11
    jmp .Lmain_loop
    
.Lmain_loop_done:
.Ldone:
    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.Lzero:
    .double 0.0
