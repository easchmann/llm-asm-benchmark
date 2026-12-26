.section .text
.globl trmm
.type trmm, @function
trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

    # stride_B = 8 * n
    movq %rsi, %r13
    shlq $3, %r13
    # stride_A = 8 * m
    movq %rdi, %r14
    shlq $3, %r14

    # r12 = n & -4 (largest multiple of 4 <= n)
    movq %rsi, %r12
    andq $-4, %r12

    # Broadcast alpha to all lanes of ymm1 (keep xmm0 as scalar alpha)
    vbroadcastsd %xmm0, %ymm1

    # i = 0, r8 = pointer to row i of B
    xorq %r9, %r9
    movq %rcx, %r8

.loop_i:
    cmpq %rdi, %r9
    jge .end_i

    # k = i + 1
    leaq 1(%r9), %r11
    cmpq %rdi, %r11
    jge .scale_row

    # Compute initial pointers for k = i+1
    # rax = A + 8*((i+1)*m + i)
    movq %r9, %rax
    imulq %r14, %rax          # 8*i*m
    addq %rdx, %rax           # A + 8*i*m
    addq %r14, %rax           # + 8*m
    leaq (%rax,%r9,8), %rax   # + 8*i

    # r10 = B + (i+1)*stride_B
    leaq (%r8,%r13), %r10

.loop_k:
    # Broadcast A[k][i] to ymm2
    vbroadcastsd (%rax), %ymm2

    # Vectorized j loop (j < r12, step 4)
    xorq %rbx, %rbx
.loop_j_vec:
    vmovupd (%r10,%rbx,8), %ymm3   # B[k][j]
    vmovupd (%r8,%rbx,8), %ymm4    # B[i][j]
    vmulpd %ymm2, %ymm3, %ymm3
    vaddpd %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .loop_j_vec

    # Scalar j loop (j from r12 to n-1)
    movq %r12, %rbx
    cmpq %rsi, %rbx
    jge .end_j_scalar
.loop_j_scalar:
    vmovsd (%r10,%rbx,8), %xmm3
    vmovsd (%r8,%rbx,8), %xmm4
    vmulsd %xmm2, %xmm3, %xmm3
    vaddsd %xmm4, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .loop_j_scalar
.end_j_scalar:

    # Next k
    addq %r14, %rax
    addq %r13, %r10
    incq %r11
    cmpq %rdi, %r11
    jl .loop_k

.scale_row:
    # Scale row i by alpha (vector part)
    xorq %rbx, %rbx
.loop_j_scale_vec:
    vmovupd (%r8,%rbx,8), %ymm3
    vmulpd %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r8,%rbx,8)
    addq $4, %rbx
    cmpq %r12, %rbx
    jl .loop_j_scale_vec

    # Scalar part: use alpha from xmm0
    movq %r12, %rbx
    cmpq %rsi, %rbx
    jge .end_scale_scalar
.loop_j_scale_scalar:
    vmovsd (%r8,%rbx,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3
    vmovsd %xmm3, (%r8,%rbx,8)
    incq %rbx
    cmpq %rsi, %rbx
    jl .loop_j_scale_scalar
.end_scale_scalar:

    # Next row i
    addq %r13, %r8
    incq %r9
    jmp .loop_i

.end_i:
    # Restore callee-saved registers
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    vzeroupper
    ret

.size trmm, .-trmm
