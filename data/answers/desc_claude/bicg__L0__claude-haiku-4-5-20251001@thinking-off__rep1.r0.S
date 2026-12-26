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
    mov r12, rdi        # m
    mov r13, rsi        # n
    mov r14, rdx        # A
    mov r15, rcx        # s
    # r8 already has q
    # r9 already has p
    mov rbx, [rsp + 56] # r (return address is at [rsp], we pushed 6 regs = 48 bytes)
    
    # Initialize s to 0
    # s[i] = 0.0 for i in [0, m)
    xor rax, rax
    cmp r12, 0
    jle .init_s_done
    
.init_s_loop:
    movsd xmm0, [rip + .zero_double]
    movsd [r15 + rax * 8], xmm0
    add rax, 1
    cmp rax, r12
    jl .init_s_loop
    
.init_s_done:
    # Main loop: for i in [0, n)
    xor r10, r10        # i counter
    jmp .outer_loop_check
    
.outer_loop:
    # Initialize q[i] = 0.0
    movsd xmm0, [rip + .zero_double]
    movsd [r8 + r10 * 8], xmm0
    
    # Inner loop: for j in [0, m)
    xor r11, r11        # j counter
    
    # Load r[i]
    movsd xmm1, [rbx + r10 * 8]  # xmm1 = r[i]
    
    jmp .inner_loop_check
    
.inner_loop:
    # A[i*m + j] is at A + (i*m + j)*8
    mov rax, r10
    imul rax, r12       # rax = i * m
    add rax, r11        # rax = i * m + j
    
    # Load A[i*m + j]
    movsd xmm2, [r14 + rax * 8]  # xmm2 = A[i*m + j]
    
    # s[j] = s[j] + r[i] * A[i*m + j]
    movsd xmm3, [r15 + r11 * 8]  # xmm3 = s[j]
    movsd xmm4, xmm1             # xmm4 = r[i]
    mulsd xmm4, xmm2             # xmm4 = r[i] * A[i*m + j]
    addsd xmm3, xmm4             # xmm3 = s[j] + r[i] * A[i*m + j]
    movsd [r15 + r11 * 8], xmm3  # s[j] = xmm3
    
    # q[i] = q[i] + A[i*m + j] * p[j]
    movsd xmm5, [r8 + r10 * 8]   # xmm5 = q[i]
    movsd xmm6, [r9 + r11 * 8]   # xmm6 = p[j]
    movsd xmm7, xmm2             # xmm7 = A[i*m + j]
    mulsd xmm7, xmm6             # xmm7 = A[i*m + j] * p[j]
    addsd xmm5, xmm7             # xmm5 = q[i] + A[i*m + j] * p[j]
    movsd [r8 + r10 * 8], xmm5   # q[i] = xmm5
    
    add r11, 1
    
.inner_loop_check:
    cmp r11, r12
    jl .inner_loop
    
    add r10, 1
    
.outer_loop_check:
    cmp r10, r13
    jl .outer_loop
    
    # Restore registers and return
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret

.section .data
.align 8
.zero_double:
    .double 0.0
