.text
.globl trmm
.type trmm, @function
trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    movq %rdi, %rbx          # m
    movq %rsi, %rbp          # n
    movq %rdx, %r12          # A
    movq %rcx, %r13          # B
    vbroadcastsd %xmm0, %ymm0   # alpha in ymm0 (also in xmm0)

    # Precompute strides in bytes
    movq %rbp, %r8
    shlq $3, %r8             # r8 = n8 = n * 8
    movq %rbx, %r9
    shlq $3, %r9             # r9 = m8 = m * 8

    # Compute number of full 4-double chunks and remainder
    movq %rbp, %rdi
    shrq $2, %rdi            # rdi = n4 = n/4
    movq %rbp, %rsi
    andq $3, %rsi            # rsi = n_rem = n%4
    shlq $5, %rdi            # rdi = n4_bytes = n4 * 32

    # Initialize base_B_i = B, pA_j_start = A + m*8 (for i=0)
    movq %r13, %r11          # base_B_i = B
    leaq (%r12,%rbx,8), %r15 # pA_j_start = A + m*8
    xorq %r14, %r14          # i = 0

.outer_loop:
    cmpq %rbx, %r14
    jge .end_outer

    # Compute pA_j_end = pA_j_start + (m-i-1)*m8
    movq %rbx, %rax
    subq %r14, %rax
    decq %rax                # count = m - i - 1
    testq %rax, %rax
    jle .no_j_loop
    imulq %r9, %rax          # count * m8
    addq %r15, %rax          # pA_j_end
    movq %rax, %r10
    jmp .has_j_loop
.no_j_loop:
    movq %r15, %r10          # pA_j_end = pA_j_start (loop will not run)
.has_j_loop:

    # Vectorized column chunks (4 doubles per iteration)
    testq %rdi, %rdi
    jz .remainder_columns
    xorq %rax, %rax          # chunk byte offset = 0

.chunk_loop:
    vmovupd (%r11,%rax,1), %ymm1   # load B[i] chunk
    vxorpd %ymm2, %ymm2, %ymm2     # accumulator = 0

    movq %r15, %rdx                # pA_j
    leaq (%r8,%r11), %rcx          # pB_j = base_B_i + n8
    cmpq %rdx, %r10
    jge .end_j_loop_vec

.j_loop_vec:
    vmovsd (%rdx), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmovupd (%rcx,%rax,1), %ymm4
    vfmadd231pd %ymm3, %ymm4, %ymm2
    addq %r9, %rdx
    addq %r8, %rcx
    cmpq %rdx, %r10
    jl .j_loop_vec

.end_j_loop_vec:
    vaddpd %ymm1, %ymm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,1)

    addq $32, %rax
    cmpq %rdi, %rax
    jl .chunk_loop

.remainder_columns:
    testq %rsi, %rsi
    jz .end_remainder

    # rcx = starting column index = n4*4
    movq %rdi, %rcx
    shrq $3, %rcx

.rem_loop:
    cmpq %rbp, %rcx
    jge .end_remainder

    vmovsd (%r11,%rcx,8), %xmm1    # B[i][k]
    vxorpd %xmm2, %xmm2, %xmm2     # accumulator = 0

    movq %r15, %rdx                # pA_j
    leaq (%r8,%r11), %rax          # pB_j = base_B_i + n8
    cmpq %rdx, %r10
    jge .end_rem_j_loop

.rem_j_loop:
    vmovsd (%rdx), %xmm3
    vmovsd (%rax,%rcx,8), %xmm4
    vfmadd231sd %xmm3, %xmm4, %xmm2
    addq %r9, %rdx
    addq %r8, %rax
    cmpq %rdx, %r10
    jl .rem_j_loop

.end_rem_j_loop:
    vaddsd %xmm1, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r11,%rcx,8)

    incq %rcx
    jmp .rem_loop

.end_remainder:
    # Advance to next row
    addq %r8, %r11                 # base_B_i += n8
    addq %r9, %r15                 # pA_j_start += m8
    addq $8, %r15                  # pA_j_start += 8  (total += (m+1)*8)
    incq %r14
    jmp .outer_loop

.end_outer:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size trmm, .-trmm
