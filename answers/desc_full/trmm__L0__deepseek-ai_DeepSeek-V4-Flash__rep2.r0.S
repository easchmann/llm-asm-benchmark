.globl trmm

.text

trmm:
    # System V calling convention:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp
    
    movq %rdi, %r12          # r12 = m
    movq %rsi, %r13          # r13 = n
    movq %rdx, %r14          # r14 = A
    movq %rcx, %r15          # r15 = B
    
    # Broadcast alpha to all lanes
    vbroadcastsd %xmm0, %ymm8
    
    # Main loop over i
    xorq %rbx, %rbx          # i = 0
.Li_loop:
    cmpq %r12, %rbx
    jge .Ldone
    
    # Loop over j
    xorq %rbp, %rbp          # j = 0
.Lj_loop:
    cmpq %r13, %rbp
    jge .Lnext_i
    
    # Load B[i*n + j] into register
    movq %r13, %rax
    imulq %rbx, %rax        # rax = i * n
    addq %rbp, %rax
    leaq (%r15,%rax,8), %r10  # r10 = &B[i*n + j]
    
    # Load original value
    vmovsd (%r10), %xmm1
    
    # Loop over k from i+1 to m-1
    leaq 1(%rbx), %r11       # k = i + 1
.Lk_loop:
    cmpq %r12, %r11
    jge .Lapply_alpha
    
    # Compute indices
    # A[k*m + i]
    movq %r12, %rax
    imulq %r11, %rax        # rax = k * m
    addq %rbx, %rax         # rax = k*m + i
    leaq (%r14,%rax,8), %r9  # r9 = &A[k*m + i]
    
    # B[k*n + j]
    movq %r13, %rax
    imulq %r11, %rax        # rax = k * n
    addq %rbp, %rax
    leaq (%r15,%rax,8), %r8  # r8 = &B[k*n + j]
    
    # Load A[k*m+i] and B[k*n+j], multiply, add
    vmovsd (%r9), %xmm2
    vmovsd (%r8), %xmm3
    vmulsd %xmm2, %xmm3, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    
    incq %r11
    jmp .Lk_loop
    
.Lapply_alpha:
    # Multiply by alpha (scalar)
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r10)
    
    incq %rbp
    jmp .Lj_loop
    
.Lnext_i:
    incq %rbx
    jmp .Li_loop
    
.Ldone:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
