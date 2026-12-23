.globl jacobi1d
jacobi1d:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double pointer)
    # rcx = B (double pointer)
    
    test %rdi, %rdi
    jz .done
    
    mov %rsi, %r11
    dec %r11                # r11 = n - 1
    
    movsd .div_const(%rip), %xmm3  # xmm3 = 3.0
    
    xor %r8, %r8            # r8 = t = 0
    
.time_loop:
    cmp %r8, %rdi
    jge .done
    
    # First inner loop: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    mov $1, %r9             # r9 = i = 1
    
.loop_b:
    cmp %r9, %r11
    jge .loop_a_start
    
    movsd -8(%rdx, %r9, 8), %xmm0  # xmm0 = A[i-1]
    movsd (%rdx, %r9, 8), %xmm1    # xmm1 = A[i]
    movsd 8(%rdx, %r9, 8), %xmm2   # xmm2 = A[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    
    movsd %xmm0, (%rcx, %r9, 8)
    
    inc %r9
    jmp .loop_b
    
.loop_a_start:
    # Second inner loop: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    mov $1, %r9             # r9 = i = 1
    
.loop_a:
    cmp %r9, %r11
    jge .time_loop_next
    
    movsd -8(%rcx, %r9, 8), %xmm0  # xmm0 = B[i-1]
    movsd (%rcx, %r9, 8), %xmm1    # xmm1 = B[i]
    movsd 8(%rcx, %r9, 8), %xmm2   # xmm2 = B[i+1]
    
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    divsd %xmm3, %xmm0
    
    movsd %xmm0, (%rdx, %r9, 8)
    
    inc %r9
    jmp .loop_a
    
.time_loop_next:
    inc %r8
    jmp .time_loop
    
.done:
    ret

.section .rodata
.align 8
.div_const:
    .double 3.0
