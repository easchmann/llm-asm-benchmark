.section .text
.globl trmv

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n
# rsi = L
# rdx = x
# rcx = y

trmv:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    
    # rdi = n
    # rsi = L
    # rdx = x
    # rcx = y
    
    mov %rdi, %r12           # r12 = n
    mov %rsi, %r13           # r13 = L
    mov %rdx, %rbx           # rbx = x
    mov %rcx, %r14           # r14 = y
    
    xor %r8, %r8             # r8 = i (row counter)
    
.loop_i:
    cmp %r8, %r12            # while i < n
    jle .done
    
    # Compute y[i] = sum(L[i][j] * x[j]) for j = 0 to i
    xorpd %xmm0, %xmm0       # xmm0 = 0.0 (accumulator)
    xor %r9, %r9             # r9 = j (column counter)
    
.loop_j:
    cmp %r9, %r8             # while j <= i
    jl .end_loop_j
    
    # Load L[i][j] = L[i*n + j]
    mov %r8, %rax
    imul %r12, %rax          # rax = i*n
    add %r9, %rax            # rax = i*n + j
    movsd (%r13,%rax,8), %xmm1  # xmm1 = L[i*n + j]
    
    # Load x[j]
    movsd (%rbx,%r9,8), %xmm2   # xmm2 = x[j]
    
    # Multiply and accumulate
    mulsd %xmm2, %xmm1        # xmm1 = L[i*n + j] * x[j]
    addsd %xmm1, %xmm0        # xmm0 += xmm1
    
    inc %r9                   # j++
    jmp .loop_j
    
.end_loop_j:
    # Store y[i] = xmm0
    movsd %xmm0, (%r14,%r8,8)
    
    inc %r8                   # i++
    jmp .loop_i
    
.done:
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
