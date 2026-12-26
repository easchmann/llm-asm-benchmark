.globl trmv
.text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    push %rbp
    mov %rsp, %rbp
    
    # Use callee-saved registers
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    mov %rdi, %r12        # r12 = n
    mov %rsi, %r13        # r13 = L
    mov %rdx, %r14        # r14 = x
    mov %rcx, %r15        # r15 = y
    
    test %r12, %r12
    jle .done             # n <= 0, nothing to do
    
    xor %r8, %r8          # i = 0
.L_row_loop:
    xor %r9, %r9          # j = 0
    xorpd %xmm0, %xmm0    # sum = 0.0
    
.L_col_loop:
    cmp %r8, %r9
    jg .skip               # if j > i, skip (upper triangle)
    
    # Compute index = i*n + j
    mov %r8, %rax
    imul %r12, %rax
    add %r9, %rax
    shl $3, %rax          # multiply by 8 for double
    
    movsd (%r13,%rax), %xmm1   # L[i*n + j]
    movsd (%r14,%r9,8), %xmm2  # x[j]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0
    
.skip:
    inc %r9
    cmp %r12, %r9
    jl .L_col_loop
    
    # Store y[i]
    movsd %xmm0, (%r15,%r8,8)
    
    inc %r8
    cmp %r12, %r8
    jl .L_row_loop
    
.done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
