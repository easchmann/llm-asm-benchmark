.section .text
.globl cholesky

cholesky:
    # rdi = n
    # rsi = A (pointer to double array)
    
    # Stack frame setup
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Save arguments
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = A
    
    # Check if n < 1
    cmp $0, %r12
    jle .return_zero
    
    xor %r14, %r14          # r14 = j (outer loop counter)
    
.loop_j:
    cmp %r14, %r12
    jle .return_zero
    
    # Calculate offset for A[j*n + j]
    mov %r14, %rax
    imul %r12, %rax         # rax = j*n
    add %r14, %rax          # rax = j*n + j
    lea (%r13, %rax, 8), %rbx   # rbx = &A[j*n + j]
    
    # d = A[j*n + j]
    movsd (%rbx), %xmm0     # xmm0 = d
    
    # Inner loop: for (long k = 0; k < j; k++)
    xor %r15, %r15          # r15 = k
    
.loop_k_subtract:
    cmp %r15, %r14
    jle .done_k_subtract
    
    # A[j*n + k] * A[j*n + k]
    mov %r14, %rax
    imul %r12, %rax         # rax = j*n
    add %r15, %rax          # rax = j*n + k
    movsd (%r13, %rax, 8), %xmm1    # xmm1 = A[j*n + k]
    mulsd %xmm1, %xmm1     # xmm1 = A[j*n + k] * A[j*n + k]
    subsd %xmm1, %xmm0     # d -= A[j*n + k] * A[j*n + k]
    
    inc %r15
    jmp .loop_k_subtract
    
.done_k_subtract:
    # Check if d > 0.0
    xorpd %xmm1, %xmm1
    comisd %xmm1, %xmm0
    jbe .not_positive
    
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0
    
    # A[j*n + j] = d
    movsd %xmm0, (%rbx)
    
    # Inner loop: for (long i = j + 1; i < n; i++)
    mov %r14, %r15
    inc %r15                # r15 = i (start at j+1)
    
.loop_i:
    cmp %r15, %r12
    jle .done_i
    
    # Calculate offset for A[i*n + j]
    mov %r15, %rax
    imul %r12, %rax         # rax = i*n
    add %r14, %rax          # rax = i*n + j
    lea (%r13, %rax, 8), %rcx   # rcx = &A[i*n + j]
    
    # s = A[i*n + j]
    movsd (%rcx), %xmm2     # xmm2 = s
    
    # Inner loop: for (long k = 0; k < j; k++)
    xor %rbx, %rbx          # rbx = k
    
.loop_k_s:
    cmp %rbx, %r14
    jle .done_k_s
    
    # A[i*n + k] * A[j*n + k]
    mov %r15, %rax
    imul %r12, %rax         # rax = i*n
    add %rbx, %rax          # rax = i*n + k
    movsd (%r13, %rax, 8), %xmm3    # xmm3 = A[i*n + k]
    
    mov %r14, %rax
    imul %r12, %rax         # rax = j*n
    add %rbx, %rax          # rax = j*n + k
    movsd (%r13, %rax, 8), %xmm4    # xmm4 = A[j*n + k]
    
    mulsd %xmm4, %xmm3     # xmm3 = A[i*n + k] * A[j*n + k]
    subsd %xmm3, %xmm2     # s -= A[i*n + k] * A[j*n + k]
    
    inc %rbx
    jmp .loop_k_s
    
.done_k_s:
    # A[i*n + j] = s / d
    movsd (%rcx), %xmm2     # Reload s from memory (since we modified it)
    
    # Recalculate s with all subtractions
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd (%r13, %rax, 8), %xmm2   # xmm2 = s
    
    xor %rbx, %rbx          # rbx = k
.loop_k_s_redo:
    cmp %rbx, %r14
    jle .done_k_s_redo
    
    mov %r15, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm3
    
    mov %r14, %rax
    imul %r12, %rax
    add %rbx, %rax
    movsd (%r13, %rax, 8), %xmm4
    
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2
    
    inc %rbx
    jmp .loop_k_s_redo
    
.done_k_s_redo:
    # Divide by d
    divsd %xmm0, %xmm2
    
    # Store result back
    mov %r15, %rax
    imul %r12, %rax
    add %r14, %rax
    movsd %xmm2, (%r13, %rax, 8)
    
    inc %r15
    jmp .loop_i
    
.done_i:
    inc %r14
    jmp .loop_j
    
.not_positive:
    # Return j + 1
    mov %r14, %rax
    inc %rax
    jmp .cleanup
    
.return_zero:
    xor %rax, %rax
    
.cleanup:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
