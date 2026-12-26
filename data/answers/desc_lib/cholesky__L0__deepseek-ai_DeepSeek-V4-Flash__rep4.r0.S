    .text
    .globl cholesky
cholesky:
    # rdi = n, rsi = A
    # Preserve callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    
    test %rdi, %rdi
    jle .done_return_zero    # n <= 0, return 0
    
    mov %rdi, %rbp          # rbp = n
    mov %rsi, %r13          # r13 = A
    
    # Loop j from 0 to n-1
    xor %r12, %r12          # r12 = j (outer loop counter)
    
.outer_loop:
    # Compute index j*n + j
    mov %r12, %rax
    imul %rbp, %rax
    add %r12, %rax
    shl $3, %rax            # multiply by 8 (sizeof(double))
    lea (%r13,%rax), %r14   # r14 = &A[j*n + j]
    
    # d = A[j*n + j]
    movsd (%r14), %xmm0     # xmm0 = d
    
    # Inner k loop for diagonal: k from 0 to j-1
    xor %rcx, %rcx          # rcx = k
    test %r12, %r12
    jle .diag_done          # if j == 0, skip
    
    # r8 = &A[j*n], r9 = &A[j*n]
    mov %r12, %rax
    imul %rbp, %rax
    shl $3, %rax
    lea (%r13,%rax), %r8    # r8 = &A[j*n + 0]
    
.diag_loop:
    movsd (%r8,%rcx,8), %xmm1   # A[j*n + k]
    mulsd %xmm1, %xmm1          # square it
    subsd %xmm1, %xmm0          # d -= term
    inc %rcx
    cmp %r12, %rcx
    jl .diag_loop
    
.diag_done:
    # Check if d > 0
    xorpd %xmm1, %xmm1
    ucomisd %xmm0, %xmm1        # compare 0 < d
    jae .failure                # if d <= 0, return j+1
    
    # d = sqrt(d)
    sqrtsd %xmm0, %xmm0
    movsd %xmm0, (%r14)          # A[j*n + j] = d
    
    # Compute 1/d for scaling
    movsd .one(%rip), %xmm5
    divsd %xmm0, %xmm5           # xmm5 = 1/d
    
    # Loop i from j+1 to n-1
    lea 1(%r12), %rbx            # rbx = i = j+1
    test %rbp, %rbp
    cmovg %rbx, %rcx             # just to preserve, we'll use rbx
    cmp %rbp, %rbx
    jge .next_j
    
    # For each i, compute s and store
    mov %r12, %rax
    imul %rbp, %rax
    shl $3, %rax
    lea (%r13,%rax), %r15        # r15 = &A[j*n + 0]
    
.i_loop:
    # Compute s = A[i*n + j]
    mov %rbx, %rax
    imul %rbp, %rax
    add %r12, %rax
    shl $3, %rax
    lea (%r13,%rax), %r14        # r14 = &A[i*n + j]
    movsd (%r14), %xmm2          # xmm2 = s
    
    # Inner k loop for s: k from 0 to j-1
    xor %rcx, %rcx
    test %r12, %r12
    jle .s_done
    
    # r8 = &A[i*n], r9 = &A[j*n]
    mov %rbx, %rax
    imul %rbp, %rax
    shl $3, %rax
    lea (%r13,%rax), %r8         # r8 = &A[i*n]
    # r15 already = &A[j*n]
    
.s_loop:
    movsd (%r8,%rcx,8), %xmm3    # A[i*n + k]
    movsd (%r15,%rcx,8), %xmm4    # A[j*n + k]
    mulsd %xmm4, %xmm3
    subsd %xmm3, %xmm2            # s -= term
    inc %rcx
    cmp %r12, %rcx
    jl .s_loop
    
.s_done:
    # A[i*n + j] = s / d
    mulsd %xmm5, %xmm2            # s * (1/d)
    movsd %xmm2, (%r14)
    
    inc %rbx
    cmp %rbp, %rbx
    jl .i_loop
    
.next_j:
    inc %r12
    cmp %rbp, %r12
    jl .outer_loop
    
    # Success: return 0
    xor %eax, %eax
    jmp .finish

.failure:
    # return j+1
    lea 1(%r12), %rax
    jmp .finish

.done_return_zero:
    xor %eax, %eax

.finish:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.section .rodata
    .align 8
.one: .double 1.0
