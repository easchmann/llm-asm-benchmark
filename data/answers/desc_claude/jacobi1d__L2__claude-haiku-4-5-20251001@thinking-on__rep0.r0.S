.section .text
.globl jacobi1d
jacobi1d:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)
    
    # Load constant 1/3.0
    movsd .LC0(%rip), %xmm15
    
    # Initialize timestep counter
    xor %r8, %r8  # r8 = t = 0
    
.time_step_loop:
    # Check if t >= tsteps, if so exit
    cmp %r8, %rdi
    jle .done
    
    # ===== Phase 1: Compute B[i] = (A[i-1] + A[i] + A[i+1]) / 3 =====
    mov $1, %r9  # r9 = i = 1
    
.phase1_loop:
    # Check loop condition: i+1 < n (i.e., i < n-1)
    mov %r9, %r10
    inc %r10
    cmp %r10, %rsi
    jle .phase1_done
    
    # Load A[i-1]
    mov %r9, %r10
    dec %r10
    movsd (%rdx, %r10, 8), %xmm0
    
    # Add A[i]
    movsd (%rdx, %r9, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add A[i+1]
    mov %r9, %r10
    inc %r10
    movsd (%rdx, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 1/3 and store to B[i]
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rcx, %r9, 8)
    
    inc %r9
    jmp .phase1_loop
    
.phase1_done:
    
    # ===== Phase 2: Compute A[i] = (B[i-1] + B[i] + B[i+1]) / 3 =====
    mov $1, %r9  # r9 = i = 1
    
.phase2_loop:
    # Check loop condition: i+1 < n (i.e., i < n-1)
    mov %r9, %r10
    inc %r10
    cmp %r10, %rsi
    jle .phase2_done
    
    # Load B[i-1]
    mov %r9, %r10
    dec %r10
    movsd (%rcx, %r10, 8), %xmm0
    
    # Add B[i]
    movsd (%rcx, %r9, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Add B[i+1]
    mov %r9, %r10
    inc %r10
    movsd (%rcx, %r10, 8), %xmm1
    addsd %xmm1, %xmm0
    
    # Multiply by 1/3 and store to A[i]
    mulsd %xmm15, %xmm0
    movsd %xmm0, (%rdx, %r9, 8)
    
    inc %r9
    jmp .phase2_loop
    
.phase2_done:
    
    # Increment timestep counter and continue
    inc %r8
    jmp .time_step_loop
    
.done:
    ret

.section .data
.align 8
.LC0:
    .double 0.3333333333333333
