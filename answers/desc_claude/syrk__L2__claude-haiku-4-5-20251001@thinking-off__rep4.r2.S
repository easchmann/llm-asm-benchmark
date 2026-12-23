.text
.globl syrk

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# rdi = n
# rsi = m
# xmm0 = alpha
# xmm1 = beta
# rdx = C
# rcx = A

syrk:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp            # Align stack to 16 bytes
    
    # Store parameters in callee-saved registers
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = m
    movsd %xmm0, %xmm14     # xmm14 = alpha (xmm14 is caller-saved, but let's use stack)
    mov $0, %rax
    movsd %xmm0, (%rsp)     # Store alpha on stack
    movsd %xmm1, %xmm15     # xmm15 = beta
    mov $8, %rax
    movsd %xmm1, -8(%rsp)   # Better approach: store both
    
    # Actually, let's use a simpler approach - store in memory temporarily
    sub $16, %rsp           # Additional space for alpha and beta
    movsd %xmm0, 0(%rsp)    # alpha at rsp+0
    movsd %xmm1, 8(%rsp)    # beta at rsp+8
    
    mov %rdx, %r14          # r14 = C
    mov %rcx, %r15          # r15 = A
    
    # Loop over rows i from 0 to n-1
    xor %r8, %r8            # r8 = i (current row)
    
loop_i:
    cmp %r12, %r8
    jge done
    
    # Loop over columns j from 0 to i (lower triangle)
    xor %r9, %r9            # r9 = j (current column)
    
loop_j:
    cmp %r8, %r9
    jg next_i
    
    # Compute C[i*n + j] = alpha * sum_k(A[i*m + k] * A[j*m + k]) + beta * C[i*n + j]
    
    # Load beta * C[i*n + j]
    mov %r8, %rax
    imul %r12, %rax         # rax = i * n
    add %r9, %rax           # rax = i * n + j
    shl $3, %rax            # Multiply by 8 for double size
    movsd (%r14, %rax), %xmm2
    
    movsd 8(%rsp), %xmm3    # Load beta
    mulsd %xmm3, %xmm2      # xmm2 = beta * C[i*n + j]
    
    # Compute sum of A[i*m + k] * A[j*m + k] for k = 0 to m-1
    xorpd %xmm4, %xmm4      # xmm4 = accumulator (sum, contains two doubles)
    xor %r10, %r10          # r10 = k
    
    # Process pairs of elements
    mov %r13, %rax
    shr $1, %rax            # rax = m / 2
    xor %r11, %r11          # r11 = pair counter
    
loop_k_pairs:
    cmp %r11, %rax
    jle loop_k_single
    
    # Load A[i*m + 2*r11] and A[i*m + 2*r11 + 1]
    mov %r8, %rbx
    imul %r13, %rbx         # rbx = i * m
    add %r11, %rbx
    add %r11, %rbx          # rbx = i * m + 2*r11
    shl $3, %rbx            # rbx = (i * m + 2*r11) * 8
    movupd (%r15, %rbx), %xmm5   # Load A[i*m + 2*r11:2*r11+2]
    
    # Load A[j*m + 2*r11] and A[j*m + 2*r11 + 1]
    mov %r9, %rbx
    imul %r13, %rbx         # rbx = j * m
    add %r11, %rbx
    add %r11, %rbx          # rbx = j * m + 2*r11
    shl $3, %rbx            # rbx = (j * m + 2*r11) * 8
    movupd (%r15, %rbx), %xmm6   # Load A[j*m + 2*r11:2*r11+2]
    
    # Multiply and accumulate
    mulpd %xmm6, %xmm5
    addpd %xmm5, %xmm4
    
    inc %r11
    jmp loop_k_pairs
    
loop_k_single:
    # Handle remaining single element if m is odd
    mov %r13, %rax
    and $1, %rax
    test %rax, %rax
    jz k_done
    
    # k = m - 1
    mov %r8, %rbx
    imul %r13, %rbx         # rbx = i * m
    add %r13, %rbx          # rbx = i * m + m
    sub $1, %rbx            # rbx = i * m + m - 1
    shl $3, %rbx            # rbx = (i * m + m - 1) * 8
    movsd (%r15, %rbx), %xmm5    # Load A[i*m + m-1]
    
    mov %r9, %rbx
    imul %r13, %rbx         # rbx = j * m
    add %r13, %rbx          # rbx = j * m + m
    sub $1, %rbx            # rbx = j * m + m - 1
    shl $3, %rbx            # rbx = (j * m + m - 1) * 8
    movsd (%r15, %rbx), %xmm6    # Load A[j*m + m-1]
    
    mulsd %xmm6, %xmm5
    addsd %xmm5, %xmm4
    
k_done:
    # Reduce xmm4 to scalar (add both packed doubles)
    movapd %xmm4, %xmm5
    unpckhpd %xmm4, %xmm5
    addsd %xmm5, %xmm4
    
    # Compute alpha * sum + beta * C[i*n + j]
    movsd 0(%rsp), %xmm6   # Load alpha
    mulsd %xmm6, %xmm4      # xmm4 = alpha * sum
    addsd %xmm2, %xmm4      # xmm4 += beta * C[i*n + j]
    
    # Store result in C[i*n + j]
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    shl $3, %rax
    movsd %xmm4, (%r14, %rax)
    
    inc %r9
    jmp loop_j
    
next_i:
    inc %r8
    jmp loop_i
    
done:
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
