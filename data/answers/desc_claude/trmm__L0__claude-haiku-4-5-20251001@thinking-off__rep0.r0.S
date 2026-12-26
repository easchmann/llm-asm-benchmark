.globl trmm

.section .text
trmm:
    # Arguments (System V x86-64 calling convention):
    # rdi = m
    # rsi = n
    # xmm0 = alpha (double)
    # rdx = A (pointer)
    # rcx = B (pointer)
    
    # Prologue
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp
    
    # Save arguments
    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13         # r13 = n
    movsd %xmm0, -8(%rbp)  # save alpha on stack
    mov %rdx, %r14         # r14 = A
    mov %rcx, %r15         # r15 = B
    
    # Check if m < 1 or n < 1
    cmp $0, %r12
    jle .Ldone
    cmp $0, %r13
    jle .Ldone
    
    xor %r8, %r8            # r8 = i (outer loop counter)
    
.Li_loop:
    cmp %r8, %r12           # if i >= m, done
    jle .Ldone
    
    xor %r9, %r9            # r9 = j (middle loop counter)
    
.Lj_loop:
    cmp %r9, %r13           # if j >= n, next i
    jle .Li_next
    
    # Calculate B[i*n + j] address
    mov %r8, %rax
    imul %r13, %rax         # rax = i * n
    add %r9, %rax           # rax = i * n + j
    lea (%r15, %rax, 8), %rbx  # rbx = &B[i*n + j]
    
    movsd (%rbx), %xmm1     # xmm1 = B[i*n + j]
    
    # Inner loop: for k from i+1 to m-1
    mov %r8, %r10
    add $1, %r10            # r10 = k = i + 1
    
.Lk_loop:
    cmp %r10, %r12          # if k >= m, end inner loop
    jle .Lk_done
    
    # Calculate A[k*m + i] address
    mov %r10, %rax
    imul %r12, %rax         # rax = k * m
    add %r8, %rax           # rax = k * m + i
    lea (%r14, %rax, 8), %rax  # rax = &A[k*m + i]
    
    # Calculate B[k*n + j] address
    mov %r10, %rcx
    imul %r13, %rcx         # rcx = k * n
    add %r9, %rcx           # rcx = k * n + j
    lea (%r15, %rcx, 8), %rcx  # rcx = &B[k*n + j]
    
    # B[i*n + j] += A[k*m + i] * B[k*n + j]
    movsd (%rax), %xmm2     # xmm2 = A[k*m + i]
    movsd (%rcx), %xmm3     # xmm3 = B[k*n + j]
    mulsd %xmm3, %xmm2      # xmm2 = A[k*m + i] * B[k*n + j]
    addsd %xmm2, %xmm1      # xmm1 += xmm2
    
    add $1, %r10            # k++
    jmp .Lk_loop
    
.Lk_done:
    # B[i*n + j] = alpha * B[i*n + j]
    movsd -8(%rbp), %xmm0   # xmm0 = alpha
    mulsd %xmm0, %xmm1      # xmm1 = alpha * B[i*n + j]
    movsd %xmm1, (%rbx)     # Store back to B[i*n + j]
    
    add $1, %r9             # j++
    jmp .Lj_loop
    
.Li_next:
    add $1, %r8             # i++
    jmp .Li_loop
    
.Ldone:
    # Epilogue
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
