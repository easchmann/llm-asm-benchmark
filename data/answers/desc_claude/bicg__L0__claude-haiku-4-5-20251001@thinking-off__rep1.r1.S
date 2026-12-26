.globl bicg

.section .text
bicg:
    # Function signature:
    # void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
    # Arguments (System V AMD64 ABI):
    # rdi = m
    # rsi = n
    # rdx = A
    # rcx = s
    # r8 = q
    # r9 = p
    # [rsp + 8] = r
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # s
    # r8 already has q
    # r9 already has p
    movq 56(%rsp), %rbx    # r (return address is at [rsp], we pushed 6 regs = 48 bytes)
    
    # Initialize s to 0
    # s[i] = 0.0 for i in [0, m)
    xorq %rax, %rax
    cmpq $0, %r12
    jle .init_s_done
    
.init_s_loop:
    movsd .zero_double(%rip), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    addq $1, %rax
    cmpq %r12, %rax
    jl .init_s_loop
    
.init_s_done:
    # Main loop: for i in [0, n)
    xorq %r10, %r10        # i counter
    jmp .outer_loop_check
    
.outer_loop:
    # Initialize q[i] = 0.0
    movsd .zero_double(%rip), %xmm0
    movsd %xmm0, (%r8, %r10, 8)
    
    # Inner loop: for j in [0, m)
    xorq %r11, %r11        # j counter
    
    # Load r[i]
    movsd (%rbx, %r10, 8), %xmm1  # xmm1 = r[i]
    
    jmp .inner_loop_check
    
.inner_loop:
    # A[i*m + j] is at A + (i*m + j)*8
    movq %r10, %rax
    imulq %r12, %rax       # rax = i * m
    addq %r11, %rax        # rax = i * m + j
    
    # Load A[i*m + j]
    movsd (%r14, %rax, 8), %xmm2  # xmm2 = A[i*m + j]
    
    # s[j] = s[j] + r[i] * A[i*m + j]
    movsd (%r15, %r11, 8), %xmm3  # xmm3 = s[j]
    movsd %xmm1, %xmm4            # xmm4 = r[i]
    mulsd %xmm2, %xmm4            # xmm4 = r[i] * A[i*m + j]
    addsd %xmm4, %xmm3            # xmm3 = s[j] + r[i] * A[i*m + j]
    movsd %xmm3, (%r15, %r11, 8)  # s[j] = xmm3
    
    # q[i] = q[i] + A[i*m + j] * p[j]
    movsd (%r8, %r10, 8), %xmm5   # xmm5 = q[i]
    movsd (%r9, %r11, 8), %xmm6   # xmm6 = p[j]
    movsd %xmm2, %xmm7            # xmm7 = A[i*m + j]
    mulsd %xmm6, %xmm7            # xmm7 = A[i*m + j] * p[j]
    addsd %xmm7, %xmm5            # xmm5 = q[i] + A[i*m + j] * p[j]
    movsd %xmm5, (%r8, %r10, 8)   # q[i] = xmm5
    
    addq $1, %r11
    
.inner_loop_check:
    cmpq %r12, %r11
    jl .inner_loop
    
    addq $1, %r10
    
.outer_loop_check:
    cmpq %r13, %r10
    jl .outer_loop
    
    # Restore registers and return
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .data
.align 8
.zero_double:
    .double 0.0
