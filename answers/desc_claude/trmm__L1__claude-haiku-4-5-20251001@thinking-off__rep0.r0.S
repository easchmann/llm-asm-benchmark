.global trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m
# rsi = n
# rdx = alpha (as double)
# rcx = A (pointer)
# r8 = B (pointer)

trmm:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Check if m < 1 or n < 1
    cmp $1, %rdi
    jl .Lend
    cmp $1, %rsi
    jl .Lend
    
    # rdi = m, rsi = n, rdx = alpha, rcx = A, r8 = B
    mov %rdi, %r12        # r12 = m
    mov %rsi, %r13        # r13 = n
    movsd %xmm0, -8(%rbp) # save alpha on stack
    mov %rcx, %r14        # r14 = A
    mov %r8, %r15         # r15 = B
    
    # Load alpha into xmm15 for later use
    movsd %xmm0, %xmm15
    
    # i loop: for i from 0 to m-1
    xor %rbx, %rbx        # rbx = i (row index)
    
.Li_loop:
    cmp %rbx, %r12
    jle .Lend
    
    # j loop: for j from 0 to n-1
    xor %r9, %r9          # r9 = j (column index)
    
.Lj_loop:
    cmp %r9, %r13
    jle .Li_next
    
    # Calculate sum from k = i+1 to m-1
    # sum = 0.0
    xorpd %xmm1, %xmm1    # xmm1 = sum (0.0)
    
    # k loop: for k from i+1 to m-1
    lea (%rbx, 1), %r10   # r10 = i+1
    
.Lk_loop:
    cmp %r10, %r12
    jle .Lk_done
    
    # Get A[k][i] = A + k*m + i
    mov %r10, %rax
    imul %r12, %rax       # rax = k*m
    add %rbx, %rax        # rax = k*m + i
    movsd (%r14,%rax,8), %xmm2  # xmm2 = A[k][i]
    
    # Get B[k][j] = B + k*n + j
    mov %r10, %rax
    imul %r13, %rax       # rax = k*n
    add %r9, %rax         # rax = k*n + j
    movsd (%r15,%rax,8), %xmm3  # xmm3 = B[k][j]
    
    # sum += A[k][i] * B[k][j]
    mulsd %xmm3, %xmm2    # xmm2 = A[k][i] * B[k][j]
    addsd %xmm2, %xmm1    # xmm1 = sum + product
    
    inc %r10
    jmp .Lk_loop
    
.Lk_done:
    # Now compute B[i][j] = alpha * (B[i][j] + sum)
    # Get B[i][j] = B + i*n + j
    mov %rbx, %rax
    imul %r13, %rax       # rax = i*n
    add %r9, %rax         # rax = i*n + j
    movsd (%r15,%rax,8), %xmm2  # xmm2 = B[i][j]
    
    # B[i][j] = B[i][j] + sum
    addsd %xmm1, %xmm2    # xmm2 = B[i][j] + sum
    
    # B[i][j] = alpha * (B[i][j] + sum)
    mulsd %xmm15, %xmm2   # xmm2 = alpha * (B[i][j] + sum)
    
    # Store back to B[i][j]
    movsd %xmm2, (%r15,%rax,8)
    
    # j++
    inc %r9
    jmp .Lj_loop
    
.Li_next:
    # i++
    inc %rbx
    jmp .Li_loop
    
.Lend:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
