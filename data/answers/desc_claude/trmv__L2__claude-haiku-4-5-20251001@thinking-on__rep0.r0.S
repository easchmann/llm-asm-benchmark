.globl trmv
.text
trmv:
    # Arguments (System V AMD64 ABI):
    # rdi = n (long)
    # rsi = L (const double *)
    # rdx = x (const double *)
    # rcx = y (double *)
    
    # Computation: y[i] = sum(L[i*n + j] * x[j] for j = 0 to i)
    # L is a lower triangular matrix stored in row-major format
    
    push %rbx           # Save callee-saved register
    push %r12           # Save callee-saved register
    
    mov %rcx, %r12      # r12 = y (save output array pointer)
    
    xor %rax, %rax      # rax = 0 (loop counter i)
    
.loop_i:
    cmp %rdi, %rax      # Compare i with n
    jge .done           # If i >= n, we're done
    
    xorpd %xmm0, %xmm0  # xmm0 = 0.0 (accumulator for y[i])
    
    mov %rdi, %rbx      # rbx = n
    imul %rax, %rbx     # rbx = i * n
    
    xor %rcx, %rcx      # rcx = 0 (inner loop counter j)
    
.loop_j:
    cmp %rax, %rcx      # Compare j with i
    jg .next_i          # If j > i, go to next i
    
    movsd (%rsi, %rbx, 8), %xmm1  # xmm1 = L[i*n + j]
    movsd (%rdx, %rcx, 8), %xmm2  # xmm2 = x[j]
    
    mulsd %xmm2, %xmm1             # xmm1 = L[i*n + j] * x[j]
    addsd %xmm1, %xmm0             # xmm0 += L[i*n + j] * x[j]
    
    inc %rcx            # j++
    inc %rbx            # index++
    jmp .loop_j
    
.next_i:
    movsd %xmm0, (%r12, %rax, 8)   # y[i] = xmm0
    
    inc %rax            # i++
    jmp .loop_i
    
.done:
    pop %r12
    pop %rbx
    ret
