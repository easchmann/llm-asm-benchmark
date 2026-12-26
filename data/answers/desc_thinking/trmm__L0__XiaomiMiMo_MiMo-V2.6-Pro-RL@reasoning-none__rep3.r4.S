    .text
    .globl trmm
    .type trmm, @function
trmm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save parameters in callee-saved registers
    movq %rdi, %r12        # r12 = m
    movq %rsi, %r13        # r13 = n
    # xmm0 = alpha (double), broadcast later
    movq %rcx, %rbx        # rbx = A
    movq %r8,  %r15        # r15 = B

    # Broadcast alpha to all lanes of ymm15
    vbroadcastsd %xmm0, %ymm15

    # Compute row strides in bytes
    leaq (%r12,%r12), %rax   # rax = m*2
    leaq (%rax,%r12,4), %rax # rax = m*2 + m*4 = m*6?  Actually let's just do m*8.
    # Simpler: A stride = m*8
    leaq (,%r12,8), %r12     # r12 = m*8 (A row stride)
    leaq (,%r13,8), %r13     # r13 = n*8 (B row stride)

    xorq %r9, %r9            # i = 0

.Li_loop:
    cmpq %r9, %rdi
    jle .L_done             # if i >= m, done

    # r10 = &A[i+1][i][:]  = A + ((i+1)*m + i)*8
    leaq 1(%r9), %rax
    imulq %rdi, %rax
    addq %r9, %rax
    leaq (%rbx,%rax,8), %r10

    # r11 = &B[i][0]  = B + i*n*8 = B + i*r13
    imulq %r13, %r9, %rax  # rax = i * r13
    leaq (%r15,%rax), %r11

    # j loop counter
    xorq %r14, %r14

.Lj_loop:
    cmpq %r14, %rsi
    jle .Lj_done

    leaq (%r11,%r14,8), %rcx  # rcx = &B[i][j]

    # Vectorized accumulation across j
    movq %r14, %r8
    andq $3, %r8
    cmpq $4, %r14
    jge .Lvec_start
    # Tail for j when less than 4 remaining at start, handle scalar
    jmp .Lscalar

.Lvec_start:
    # Process 4 elements at a time
    movq %r14, %r8
    andq $~3, %r8          # Round down next j to multiple of 4
    # Actually, process from current j up to max multiple of 4

    vmovupd (%rcx), %ymm2   # ymm2 = B[i][j..j+3]

    # Set up k loop
    movq %r9, %rax
    incq %rax               # rax = k start (i+1)
    movq %r10, %r8          # r8 = &A[k][i]
    leaq (%rcx,%r13), %rsi  # rsi = &B[k][j]  (begin at B[i+1][j])

.Lk_vec_loop:
    cmpq %rax, %rdi
    jle .Lk_vec_done

    vmovsd (%r8), %xmm3     # A[k][i]
    vinsertf128 $0, %xmm3, %ymm3, %ymm3  # broadcast double to all 4 lanes
    vbroadcastsd %xmm3, %ymm3

    vmovupd (%rsi), %ymm4   # B[k][j..j+3]
    vmulpd %ymm3, %ymm4, %ymm4
    vaddpd %ymm4, %ymm2, %ymm2

    addq %r12, %r8          # advance A row
    addq %r13, %rsi         # advance B row
    incq %rax
    jmp .Lk_vec_loop

.Lk_vec_done:
    # scale by alpha
    vmulpd %ymm15, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)

    addq $4, %r14
    jmp .Lj_loop

.Lscalar:
    # scalar accumulation for B[i][j]
    vmovsd (%rcx), %xmm2

    # k loop
    movq %r9, %rax
    incq %rax
    movq %r10, %r8
    leaq (%rcx,%r13), %rsi

.Lk_scalar_loop:
    cmpq %rax, %rdi
    jle .Lk_scalar_done

    vmovsd (%r8), %xmm3
    vmovsd (%rsi), %xmm4
    vmulsd %xmm3, %xmm4, %xmm4
    vaddsd %xmm4, %xmm2, %xmm2

    addq %r12, %r8
    addq %r13, %rsi
    incq %rax
    jmp .Lk_scalar_loop

.Lk_scalar_done:
    vmulsd %xmm2, %xmm0, %xmm2
    vmovsd %xmm2, (%rcx)

    incq %r14
    jmp .Lj_loop

.Lj_done:
    incq %r9
    jmp .Li_loop

.L_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
