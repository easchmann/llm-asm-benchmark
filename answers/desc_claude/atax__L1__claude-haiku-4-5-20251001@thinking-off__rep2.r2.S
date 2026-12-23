.globl atax

.text
atax:
    # Arguments (System V x86-64):
    # rdi = m
    # rsi = n
    # rdx = A (pointer)
    # rcx = x (pointer)
    # r8 = y (pointer)
    # r9 = tmp (pointer)
    
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12          # r12 = m
    mov %rsi, %r13          # r13 = n
    mov %rdx, %r14          # r14 = A
    mov %rcx, %r15          # r15 = x
    # r8 = y, r9 = tmp (already in right regs)
    
    # Initialize y to 0
    vxorpd %ymm0, %ymm0, %ymm0
    xor %rbx, %rbx          # counter
    
.Linit_y_loop:
    cmp %rbx, %r13
    jge .Linit_y_done
    
    vmovsd %xmm0, (%r8, %rbx, 8)
    add $1, %rbx
    jmp .Linit_y_loop
    
.Linit_y_done:
    xor %r10, %r10          # i = 0 (row counter)
    
.Lrow_loop:
    cmp %r10, %r12
    jge .Lend
    
    # Compute tmp[i] = sum over j of A[i][j] * x[j]
    vxorpd %ymm0, %ymm0, %ymm0    # accumulator for sum
    xor %rbx, %rbx                # j = 0
    
.Lsum_loop:
    cmp %rbx, %r13
    jge .Lsum_loop_done
    
    # Calculate offset: A[i*n + j]
    mov %r10, %rax
    imul %r13, %rax         # rax = i*n
    add %rbx, %rax          # rax = i*n + j
    
    vmovsd (%r14, %rax, 8), %xmm1    # xmm1 = A[i][j]
    vmovsd (%r15, %rbx, 8), %xmm2    # xmm2 = x[j]
    vmulsd %xmm2, %xmm1, %xmm1       # xmm1 = A[i][j] * x[j]
    vaddsd %xmm1, %xmm0, %xmm0       # accumulate
    
    add $1, %rbx
    jmp .Lsum_loop
    
.Lsum_loop_done:
    # Store tmp[i]
    vmovsd %xmm0, (%r9, %r10, 8)
    
    # Update y: for each j, y[j] += A[i][j] * tmp[i]
    xor %rbx, %rbx          # j = 0
    
.Lupdate_y_loop:
    cmp %rbx, %r13
    jge .Lupdate_y_loop_done
    
    # Calculate offset: A[i*n + j]
    mov %r10, %rax
    imul %r13, %rax         # rax = i*n
    add %rbx, %rax          # rax = i*n + j
    
    vmovsd (%r14, %rax, 8), %xmm1    # xmm1 = A[i][j]
    vmovsd (%r9, %r10, 8), %xmm2     # xmm2 = tmp[i]
    vmulsd %xmm2, %xmm1, %xmm1       # xmm1 = A[i][j] * tmp[i]
    vmovsd (%r8, %rbx, 8), %xmm3     # xmm3 = y[j]
    vaddsd %xmm1, %xmm3, %xmm3       # xmm3 = y[j] + A[i][j]*tmp[i]
    vmovsd %xmm3, (%r8, %rbx, 8)     # store back to y[j]
    
    add $1, %rbx
    jmp .Lupdate_y_loop
    
.Lupdate_y_loop_done:
    add $1, %r10
    jmp .Lrow_loop
    
.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
