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
    # [rsp + 8] = r (after we push rbp)
    
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    
    # Save arguments
    mov %rdi, %r12        # m
    mov %rsi, %r13        # n
    mov %rdx, %r14        # A
    mov %rcx, %r15        # s
    # r8 already has q
    # r9 already has p
    mov 56(%rsp), %rbx    # r (return address at [rsp], 6 pushed regs = 48 bytes + rbp = 8 bytes = 56 bytes)
    
    # Initialize s to 0
    # s[i] = 0.0 for i in [0, m)
    xor %rax, %rax
    cmp %r12, %rax
    jge .init_s_done
    
.init_s_loop:
    movsd .zero_double(%rip), %xmm0
    movsd %xmm0, (%r15, %rax, 8)
    add $1, %rax
    cmp %r12, %rax
    jl .init_s_loop
    
.init_s_done:
    # Main loop: for i in [0, n)
    xor %r10, %r10        # i counter
    jmp .outer_loop_check
    
.outer_loop:
    # Initialize q[i] = 0.0
    movsd .zero_double(%rip), %xmm0
    movsd %xmm0, (%r8, %r10, 8)
    
    # Inner loop: for j in [0, m)
    xor %r11, %r11        # j counter
    
    # Load r[i]
    movsd (%rbx, %r10, 8), %xmm1  # xmm1 = r[i]
    
    jmp .inner_loop_check
    
.inner_loop:
    # A[i*m + j] is at A + (i*m + j)*8
    mov %r10, %rax
    imul %r12, %rax       # rax = i * m
    add %r11, %rax        # rax = i * m + j
    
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
    
    add $1, %r11
    
.inner_loop_check:
    cmp %r12, %r11
    jl .inner_loop
    
    add $1, %r10
    
.outer_loop_check:
    cmp %r13, %r10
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
