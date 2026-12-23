.text
.globl fft

fft:
    # Arguments (System V AMD64):
    # %rdi = n
    # %rsi = tw pointer
    # %rdx = x pointer
    # %rcx = y pointer
    
    pushq %rbp
    movq %rsp, %rbp
    
    # Check if n == 1
    cmpq $1, %rdi
    jne .process_n_gt_1
    
    # n=1 case: y[0] = x[0] (since w(0) = 1)
    movsd (%rdx), %xmm0       # x[0] real
    movsd 8(%rdx), %xmm1      # x[0] imag
    movsd %xmm0, (%rcx)       # y[0] real
    movsd %xmm1, 8(%rcx)      # y[0] imag
    
    popq %rbp
    ret
    
.process_n_gt_1:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp    # Stack alignment
    
    movq %rdi, %r12    # r12 = n
    movq %rsi, %r13    # r13 = tw
    movq %rdx, %r14    # r14 = x
    movq %rcx, %r15    # r15 = y
    
    # Main loop k = 0 to n-1
    xorq %rbx, %rbx    # rbx = k
    
.k_loop:
    cmpq %r12, %rbx
    jge .k_loop_end
    
    # Initialize accumulator for y[k] = 0
    xorpd %xmm0, %xmm0   # y_real = 0
    xorpd %xmm1, %xmm1   # y_imag = 0
    
    # Inner loop j = 0 to n-1
    xorq %r8, %r8      # r8 = j
    
.j_loop:
    cmpq %r12, %r8
    jge .j_loop_end
    
    # Calculate m = (j * k) mod n
    movq %r8, %rax
    imulq %rbx, %rax       # rax = j * k
    xorq %rdx, %rdx        # rdx = 0
    movq %r12, %r9         # r9 = n (divisor)
    divq %r9                # rax = quotient, rdx = remainder (m)
    movq %rdx, %r10        # r10 = m
    
    # Load x[j]
    movq %r8, %rax
    shlq $1, %rax      # offset = j * 2
    movsd (%r14, %rax, 8), %xmm2      # x_real
    movsd 8(%r14, %rax, 8), %xmm3     # x_imag
    
    # Determine if m < n/2
    movq %r12, %r9
    shrq $1, %r9       # r9 = n/2
    
    cmpq %r9, %r10
    jl .load_tw_positive
    
    # m >= n/2: w[m] = -tw[m - n/2]
    movq %r10, %rax
    subq %r9, %rax     # rax = m - n/2
    shlq $1, %rax      # offset = (m - n/2) * 2
    movsd (%r13, %rax, 8), %xmm4      # tw_real
    movsd 8(%r13, %rax, 8), %xmm5     # tw_imag
    # Negate by XORing with sign bit
    leaq .neg_mask(%rip), %r9
    xorpd (%r9), %xmm4
    xorpd (%r9), %xmm5
    jmp .multiply_x_w
    
.load_tw_positive:
    # m < n/2: w[m] = tw[m]
    movq %r10, %rax
    shlq $1, %rax      # offset = m * 2
    movsd (%r13, %rax, 8), %xmm4      # tw_real
    movsd 8(%r13, %rax, 8), %xmm5     # tw_imag
    
.multiply_x_w:
    # Complex multiplication: (x_real + x_imag*i) * (w_real + w_imag*i)
    # = (x_real*w_real - x_imag*w_imag) + i(x_real*w_imag + x_imag*w_real)
    
    movsd %xmm2, %xmm6     # xmm6 = x_real
    movsd %xmm3, %xmm7     # xmm7 = x_imag
    
    mulsd %xmm4, %xmm6     # xmm6 = x_real * w_real
    mulsd %xmm5, %xmm7     # xmm7 = x_imag * w_imag
    subsd %xmm7, %xmm6     # xmm6 = x_real*w_real - x_imag*w_imag
    
    movsd %xmm2, %xmm7     # xmm7 = x_real
    movsd %xmm3, %xmm8     # xmm8 = x_imag
    mulsd %xmm5, %xmm7     # xmm7 = x_real * w_imag
    mulsd %xmm4, %xmm8     # xmm8 = x_imag * w_real
    addsd %xmm8, %xmm7     # xmm7 = x_real*w_imag + x_imag*w_real
    
    # Add to accumulator
    addsd %xmm6, %xmm0     # y_real += real_part
    addsd %xmm7, %xmm1     # y_imag += imag_part
    
    # Next j
    incq %r8
    jmp .j_loop
    
.j_loop_end:
    # Store y[k]
    movq %rbx, %rax
    shlq $1, %rax      # offset = k * 2
    movsd %xmm0, (%r15, %rax, 8)      # y[2k] = y_real
    movsd %xmm1, 8(%r15, %rax, 8)     # y[2k+1] = y_imag
    
    # Next k
    incq %rbx
    jmp .k_loop
    
.k_loop_end:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .rodata
.align 8
.neg_mask:
    .quad 0x8000000000000000
