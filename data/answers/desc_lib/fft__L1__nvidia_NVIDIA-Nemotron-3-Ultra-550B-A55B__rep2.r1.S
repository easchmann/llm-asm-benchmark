.section .text
.globl fft
.type fft, @function
fft:
    # rdi = n, rsi = tw, rdx = x, rcx = y
    cmpq $1, %rdi
    je .n_eq_1

    # Save callee-saved registers
    pushq %rbx
    pushq %r12

    # Register assignment:
    # r8  = n
    # r9  = n/2
    # r10 = mask (n-1)
    # r11 = tw base
    # rsi = x base
    # rdi = y base
    # rcx = k (outer loop counter)
    # rbx = 2*j (inner loop double index)
    # r12 = 2*n
    movq %rdi, %r8
    movq %rdi, %r9
    shrq $1, %r9                # n/2
    leaq -1(%rdi), %r10         # mask = n-1
    movq %rsi, %r11             # tw
    movq %rdx, %rsi             # x
    movq %rcx, %rdi             # y
    xorq %rcx, %rcx             # k = 0
    leaq (%r8,%r8), %r12        # 2*n

    # Load sign mask for negation (high bit of each double)
    vmovdqa neg_mask(%rip), %xmm6

.outer_loop:
    # Initialize accumulators for y[k]
    vxorpd %xmm0, %xmm0, %xmm0  # acc_re
    vxorpd %xmm1, %xmm1, %xmm1  # acc_im
    xorq %rbx, %rbx             # j2 = 0

.inner_loop:
    # Load x[j] (real and imag)
    vmovsd (%rsi,%rbx,8), %xmm2         # x_re
    vmovsd 8(%rsi,%rbx,8), %xmm3        # x_im

    # Compute idx = (j * k) mod n, where j = rbx/2
    movq %rbx, %rax
    shrq $1, %rax             # rax = j
    mulq %rcx                 # rdx:rax = j * k
    andq %r10, %rax           # idx = (j*k) & (n-1)

    # Load w[idx] from twiddle table
    cmpq %r9, %rax
    jge .negate_w             # if idx >= n/2, use -tw[idx - n/2]

    # Positive twiddle factor
    movq %rax, %rdx
    shlq $4, %rdx             # rdx = idx * 16
    vmovsd (%r11,%rdx), %xmm4     # w_re
    vmovsd 8(%r11,%rdx), %xmm5    # w_im
    jmp .w_done

.negate_w:
    # Negative twiddle factor: w = -tw[idx - n/2]
    subq %r9, %rax
    movq %rax, %rdx
    shlq $4, %rdx
    vmovsd (%r11,%rdx), %xmm4
    vmovsd 8(%r11,%rdx), %xmm5
    vxorpd %xmm6, %xmm4, %xmm4    # negate
    vxorpd %xmm6, %xmm5, %xmm5

.w_done:
    # Complex multiply: t = x * w
    # t_re = x_re*w_re - x_im*w_im
    # t_im = x_re*w_im + x_im*w_re
    vmulsd %xmm4, %xmm2, %xmm7    # x_re * w_re
    vmulsd %xmm5, %xmm3, %xmm8    # x_im * w_im
    vsubsd %xmm8, %xmm7, %xmm7    # t_re
    vmulsd %xmm5, %xmm2, %xmm8    # x_re * w_im
    vmulsd %xmm4, %xmm3, %xmm9    # x_im * w_re
    vaddsd %xmm9, %xmm8, %xmm8    # t_im

    # Accumulate
    vaddsd %xmm7, %xmm0, %xmm0
    vaddsd %xmm8, %xmm1, %xmm1

    # Next j
    addq $2, %rbx
    cmpq %r12, %rbx
    jne .inner_loop

    # Store y[k]
    leaq (%rcx,%rcx), %rdx        # rdx = 2*k
    vmovsd %xmm0, (%rdi,%rdx,8)
    vmovsd %xmm1, 8(%rdi,%rdx,8)

    # Next k
    incq %rcx
    cmpq %r8, %rcx
    jne .outer_loop

    popq %r12
    popq %rbx
    ret

.n_eq_1:
    # n == 1: y[0] = x[0] (since w(0) = 1)
    vmovsd (%rdx), %xmm0
    vmovsd 8(%rdx), %xmm1
    vmovsd %xmm0, (%rcx)
    vmovsd %xmm1, 8(%rcx)
    ret

.size fft, .-fft

.section .rodata
.align 16
neg_mask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000

