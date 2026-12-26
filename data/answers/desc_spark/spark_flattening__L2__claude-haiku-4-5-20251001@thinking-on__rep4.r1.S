.text
.globl spark_flattening
spark_flattening:
    testq %rdi, %rdi
    jle .L_return
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    
    movq %rdi, %r12          # r12 = n
    movq %rsi, %r13          # r13 = q
    movq %rdx, %r14          # r14 = flat
    
    xorq %rbx, %rbx          # rbx = 0 (loop counter i)
    
.L_loop_i:
    cmpq %r12, %rbx
    jge .L_done_loop
    
    subq $24, %rsp            # allocate space for 3 doubles
    
    movq %rbx, %rax
    decq %rax                 # rax = i - 1
    call .L_compute_f
    movsd %xmm0, (%rsp)       # store f_{i-1}
    
    movq %rbx, %rax           # rax = i
    call .L_compute_f
    movsd %xmm0, 8(%rsp)      # store f_i
    
    movq %rbx, %rax
    incq %rax                 # rax = i + 1
    call .L_compute_f
    movsd %xmm0, 16(%rsp)     # store f_{i+1}
    
    movsd (%rsp), %xmm0
    minsd 8(%rsp), %xmm0
    minsd 16(%rsp), %xmm0
    
    movsd %xmm0, (%r14,%rbx,8)
    
    addq $24, %rsp
    incq %rbx
    jmp .L_loop_i
    
.L_done_loop:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    
.L_return:
    ret

.L_compute_f:
    # rax contains j
    # Compute base offset: 56*j + 168
    movq %rax, %rcx
    imulq $56, %rcx
    addq $168, %rcx           # rcx = base offset for cell j
    
    # Compute Delta p_j = |p_{j+1} - p_{j-1}|
    movsd 88(%r13,%rcx), %xmm0      # xmm0 = p_{j+1}
    subsd -24(%r13,%rcx), %xmm0     # xmm0 -= p_{j-1}
    
    # Take absolute value
    movsd %xmm0, %xmm1
    xorpd %xmm2, %xmm2
    subsd %xmm0, %xmm2
    maxsd %xmm2, %xmm0              # xmm0 = |xmm0|
    movsd %xmm0, %xmm2              # xmm2 = Delta p_j
    
    # Compute |p_{j+2} - p_{j-2}|
    movsd 144(%r13,%rcx), %xmm0     # xmm0 = p_{j+2}
    subsd -80(%r13,%rcx), %xmm0     # xmm0 -= p_{j-2}
    
    # Take absolute value
    xorpd %xmm3, %xmm3
    subsd %xmm0, %xmm3
    maxsd %xmm3, %xmm0              # xmm0 = |xmm0|
    
    # max(eta, |p_{j+2} - p_{j-2}|)
    movsd .LC_eta(%rip), %xmm4
    maxsd %xmm4, %xmm0              # xmm0 = max(eta, ...)
    
    # b_j = Delta p_j / max(eta, |p_{j+2} - p_{j-2}|)
    movsd %xmm2, %xmm1              # xmm1 = Delta p_j
    divsd %xmm0, %xmm1              # xmm1 = b_j
    
    # Z_j = Delta p_j / (gamma_j * p_j)
    movsd 40(%r13,%rcx), %xmm3      # xmm3 = gamma_j
    movsd 32(%r13,%rcx), %xmm4      # xmm4 = p_j
    mulsd %xmm4, %xmm3              # xmm3 = gamma_j * p_j
    movsd %xmm2, %xmm0              # xmm0 = Delta p_j
    divsd %xmm3, %xmm0              # xmm0 = Z_j
    
    # a_j = max(0, min(1, (0.85 - b_j) / 0.1))
    movsd .LC_085(%rip), %xmm4      # xmm4 = 0.85
    subsd %xmm1, %xmm4              # xmm4 = 0.85 - b_j
    divsd .LC_01(%rip), %xmm4       # xmm4 = (0.85 - b_j) / 0.1
    movsd .LC_1(%rip), %xmm5
    minsd %xmm5, %xmm4              # xmm4 = min(1, ...)
    xorpd %xmm5, %xmm5
    maxsd %xmm5, %xmm4              # xmm4 = max(0, ...) = a_j
    movsd %xmm4, %xmm5              # xmm5 = a_j
    
    # Check if u_{j+1} < u_{j-1}
    movsd 64(%r13,%rcx), %xmm6      # xmm6 = u_{j+1}
    movsd -48(%r13,%rcx), %xmm7     # xmm7 = u_{j-1}
    comisd %xmm6, %xmm7             # compare u_{j-1} with u_{j+1}
    jbe .L_compute_f_else           # jump if u_{j-1} <= u_{j+1}
    
    # u_{j+1} < u_{j-1}
    # f_j = max(a_j, min(1, (0.75 - Z_j) / 0.5))
    movsd .LC_075(%rip), %xmm4      # xmm4 = 0.75
    subsd %xmm0, %xmm4              # xmm4 = 0.75 - Z_j
    divsd .LC_05(%rip), %xmm4       # xmm4 = (0.75 - Z_j) / 0.5
    movsd .LC_1(%rip), %xmm6
    minsd %xmm6, %xmm4              # xmm4 = min(1, ...)
    maxsd %xmm5, %xmm4              # xmm4 = max(a_j, ...) = f_j
    movsd %xmm4, %xmm0              # xmm0 = f_j
    ret
    
.L_compute_f_else:
    movsd .LC_1(%rip), %xmm0        # xmm0 = 1.0
    ret

.section .rodata
.LC_0: .double 0.0
.LC_1: .double 1.0
.LC_01: .double 0.1
.LC_05: .double 0.5
.LC_075: .double 0.75
.LC_085: .double 0.85
.LC_eta: .double 1e-99
