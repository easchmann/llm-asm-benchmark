.text
.globl jacobi1d

jacobi1d:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    
    # Check if tsteps < 1 or n < 3
    cmp $0, %rdi
    jle .return
    cmp $3, %rsi
    jl .return
    
    # Save callee-saved registers
    push %rbx
    push %r12
    
    mov %rsi, %r10          # r10 = n
    mov %rdx, %r11          # r11 = A
    mov %rcx, %r12          # r12 = B
    
    xor %r8, %r8            # r8 = iteration counter
    
    # Prepare constant 3.0 in xmm3
    movsd .div3(%rip), %xmm3
    
.time_loop:
    cmp %rdi, %r8
    jge .done
    
    # Update B: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    mov $1, %r9             # i = 1
    lea -1(%r10), %rbx      # rbx = n - 1
    
.b_loop:
    cmp %rbx, %r9
    jge .b_loop_end
    
    # Load A[i-1], A[i], A[i+1]
    movsd -8(%r11, %r9, 8), %xmm0
    movsd 0(%r11, %r9, 8), %xmm1
    movsd 8(%r11, %r9, 8), %xmm2
    
    # B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    
    movsd %xmm0, 0(%r12, %r9, 8)
    
    inc %r9
    jmp .b_loop
    
.b_loop_end:
    # Update A: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    mov $1, %r9
    
.a_loop:
    cmp %rbx, %r9
    jge .a_loop_end
    
    # Load B[i-1], B[i], B[i+1]
    movsd -8(%r12, %r9, 8), %xmm0
    movsd 0(%r12, %r9, 8), %xmm1
    movsd 8(%r12, %r9, 8), %xmm2
    
    # A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    
    movsd %xmm0, 0(%r11, %r9, 8)
    
    inc %r9
    jmp .a_loop
    
.a_loop_end:
    inc %r8
    jmp .time_loop
    
.done:
    pop %r12
    pop %rbx
    
.return:
    ret

.section .rodata
.div3:
    .double 3.0
