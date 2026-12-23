.globl atax
.text
atax:
    # Arguments (System V AMD64 ABI):
    # %rdi = m (number of rows)
    # %rsi = n (number of columns)
    # %rdx = A (pointer to m x n matrix, row-major)
    # %rcx = x (pointer to n-element vector)
    # %r8  = y (pointer to n-element output vector)
    # %r9  = tmp (pointer to m-element scratch vector)
    
    # Phase 1: Compute tmp = A * x
    # tmp[i] = sum over j of A[i*n + j] * x[j]
    
    xor %r10, %r10              # r10 = i (row index)
    
loop_i_first:
    cmp %rdi, %r10
    jge first_phase_done
    
    pxor %xmm0, %xmm0           # xmm0 = accumulator for tmp[i]
    xor %r11, %r11              # r11 = j (column index)
    
loop_j_first:
    cmp %rsi, %r11
    jge first_j_done
    
    # Calculate index: i*n + j
    mov %r10, %rax
    imul %rsi, %rax             # rax = i * n
    add %r11, %rax              # rax = i*n + j
    
    # Load A[i*n + j] and x[j], multiply, accumulate
    movsd (%rdx, %rax, 8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%rcx, %r11, 8), %xmm2   # xmm2 = x[j]
    mulsd %xmm2, %xmm1             # xmm1 *= xmm2
    addsd %xmm1, %xmm0             # xmm0 += xmm1
    
    inc %r11
    jmp loop_j_first
    
first_j_done:
    # Store tmp[i]
    movsd %xmm0, (%r9, %r10, 8)
    inc %r10
    jmp loop_i_first
    
first_phase_done:
    # Phase 2: Compute y = A^T * tmp
    # y[j] = sum over i of A[i*n + j] * tmp[i]
    
    xor %r11, %r11              # r11 = j (column index)
    
loop_j_second:
    cmp %rsi, %r11
    jge done
    
    pxor %xmm0, %xmm0           # xmm0 = accumulator for y[j]
    xor %r10, %r10              # r10 = i (row index)
    
loop_i_second:
    cmp %rdi, %r10
    jge second_i_done
    
    # Calculate index: i*n + j
    mov %r10, %rax
    imul %rsi, %rax             # rax = i * n
    add %r11, %rax              # rax = i*n + j
    
    # Load A[i*n + j] and tmp[i], multiply, accumulate
    movsd (%rdx, %rax, 8), %xmm1   # xmm1 = A[i*n + j]
    movsd (%r9, %r10, 8), %xmm2    # xmm2 = tmp[i]
    mulsd %xmm2, %xmm1             # xmm1 *= xmm2
    addsd %xmm1, %xmm0             # xmm0 += xmm1
    
    inc %r10
    jmp loop_i_second
    
second_i_done:
    # Store y[j]
    movsd %xmm0, (%r8, %r11, 8)
    inc %r11
    jmp loop_j_second
    
done:
    ret
