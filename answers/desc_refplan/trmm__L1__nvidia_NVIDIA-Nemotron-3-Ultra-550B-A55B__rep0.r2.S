.section .text
.code64
.globl trmm
.type trmm, @function
trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # r12 = n_vec = n & -4 (number of columns processed in vector chunks)
    movq %rsi, %r12
    andq $-4, %r12

    # r13 = stride_B = 8 * n (row stride of B in bytes)
    movq %rsi, %r13
    shlq $3, %r13

    # r14 = stride_A = 8 * m (row stride of A in bytes)
    movq %rdi, %r14
    shlq $3, %r14

    # Broadcast alpha to all lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Initialize row index i = 0, pointer to row i of B
    xorq %r9, %r9
    movq %rcx, %r8

.Louter:
    cmpq %rdi, %r9          # if i >= m, exit outer loop
    jge .Lend_outer

    # Initialize k = i + 1
    leaq 1(%r9), %r11

    # Initialize pointer to row k of B: B_k = B_i + stride_B
    leaq (%r8,%r13), %r10

    # Compute initial pointer to A[k][i] for k = i+1:
    # A_ki = A + 8*((i+1)*m + i) = A + stride_A + i*stride_A + 8*i
    movq %r9, %rax
    imulq %r14, %rax        # rax = i * 8*m
    addq %r14, %rax         # + 8*m
    leaq (%rax,%r9,8), %rax # + 8*i
    addq %rdx, %rax         # + A

.Linner:
    cmpq %rdi, %r11         # if k >= m, exit inner loop
    jge .Lend_inner

    # Load A[k][i] into xmm1 and broadcast to ymm2
    vmovsd (%rax), %xmm1
    vbroadcastsd %xmm1, %ymm2

    # Vector loop over columns (4 doubles per iteration)
    xorq %rbx, %rbx
    testq %r12, %r12
    jle .Lscalar_start      # skip vector loop if n_vec == 0

.Lvec_loop:
    vmovupd (%r10,%rbx,8), %ymm3   # load B[k][j..j+3]
    vmulpd %ymm2, %ymm3, %ymm3     # multiply by A[k][i]
    vaddpd (%r8,%rbx,8), %ymm3, %ymm3 # add B[i][j..j+3]
    vmovupd %ymm3, (%r8,%rbx,8)    # store back to B[i][j..j+3]
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lvec_loop

.Lscalar_start:
    # Scalar loop for remaining columns
    movq %r12, %rbx
.Lscalar_loop:
    cmpq %rsi, %rbx
    jge .Lend_scalar
    vmovsd (%r10,%rbx,8), %xmm3   # load B[k][j]
    vmulsd %xmm1, %xmm3, %xmm3    # multiply by A[k][i]
    vaddsd (%r8,%rbx,8), %xmm3, %xmm3 # add B[i][j]
    vmovsd %xmm3, (%r8,%rbx,8)    # store back to B[i][j]
    incq %rbx
    jmp .Lscalar_loop

.Lend_scalar:
    # Advance to next k
    incq %r11
    addq %r13, %r10        # B_k += stride_B
    addq %r14, %rax        # A_ki += stride_A
    jmp .Linner

.Lend_inner:
    # Scale row i by alpha
    # Vector scale
    xorq %rbx, %rbx
    testq %r12, %r12
    jle .Lscale_scalar_start
.Lscale_vec:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .Lscale_vec

.Lscale_scalar_start:
    # Scalar scale
    movq %r12, %rbx
.Lscale_scalar:
    cmpq %rsi, %rbx
    jge .Lend_scale_scalar
    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    jmp .Lscale_scalar

.Lend_scale_scalar:
    # Advance to next row i
    incq %r9
    addq %r13, %r8         # B_i += stride_B
    jmp .Louter

.Lend_outer:
    vzeroupper
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size trmm, .-trmm
