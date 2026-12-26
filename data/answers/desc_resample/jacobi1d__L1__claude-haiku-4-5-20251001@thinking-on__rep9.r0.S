.section .rodata
.align 8
three: .double 3.0

.section .text
.globl jacobi1d
jacobi1d:
    # Arguments (System V x86-64 calling convention):
    # rdi = tsteps
    # rsi = n
    # rdx = *A
    # rcx = *B
    
    test rdi, rdi
    jle .end
    
    xor r8, r8              # r8 = timestep counter
    
.time_loop:
    cmp r8, rdi
    jge .end
    
    # Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 for i from 1 to n-2
    mov $1, r9              # r9 = i
    lea -1(%rsi), r10       # r10 = n - 1 (loop limit)
    
.phase1_loop:
    cmp r9, r10
    jge .phase1_end
    
    # Load A[i-1], A[i], A[i+1] using base address A[i-1]
    lea -8(%rdx, r9, 8), r11
    movsd (%r11), %xmm0     # xmm0 = A[i-1]
    movsd 8(%r11), %xmm1    # xmm1 = A[i]
    movsd 16(%r11), %xmm2   # xmm2 = A[i+1]
    
    # Sum and divide by 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd three(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # Store to B[i]
    movsd %xmm0, (%rcx, r9, 8)
    
    inc r9
    jmp .phase1_loop
    
.phase1_end:
    # Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 for i from 1 to n-2
    mov $1, r9              # r9 = i
    lea -1(%rsi), r10       # r10 = n - 1 (loop limit)
    
.phase2_loop:
    cmp r9, r10
    jge .phase2_end
    
    # Load B[i-1], B[i], B[i+1] using base address B[i-1]
    lea -8(%rcx, r9, 8), r11
    movsd (%r11), %xmm0     # xmm0 = B[i-1]
    movsd 8(%r11), %xmm1    # xmm1 = B[i]
    movsd 16(%r11), %xmm2   # xmm2 = B[i+1]
    
    # Sum and divide by 3
    addsd %xmm1, %xmm0
    addsd %xmm2, %xmm0
    movsd three(%rip), %xmm3
    divsd %xmm3, %xmm0
    
    # Store to A[i]
    movsd %xmm0, (%rdx, r9, 8)
    
    inc r9
    jmp .phase2_loop
    
.phase2_end:
    inc r8                  # Next timestep
    jmp .time_loop
    
.end:
    ret
