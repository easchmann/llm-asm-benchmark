.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack before modifying rsp
    movq    8(%rsp), %r10          # r pointer (caller-saved)

    # Save callee-saved registers (rbp, rbx, r12, r13, r14) for 16-byte stack alignment
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Move arguments to callee-saved / convenient registers
    movq    %rdi, %r12             # m (columns)
    movq    %rsi, %rsi             # n (rows) - keep in rsi as loop counter
    movq    %rdx, %rbp             # A base pointer (current row)
    movq    %rcx, %r14             # s pointer
    movq    %r8,  %r11             # q pointer (current element)
    movq    %r9,  %r13             # p pointer
    # r10 already holds r pointer (current element)

    # Initialize s[0..m-1] = 0 using vector stores
    vxorpd  %ymm0, %ymm0, %ymm0    # zero vector
    xorq    %rdi, %rdi             # column index
    cmpq    $4, %r12
    jl      .Lzero_tail
.Lzero_vec:
    vmovupd %ymm0, (%r14, %rdi, 8)
    addq    $4, %rdi
    cmpq    %r12, %rdi
    jl      .Lzero_vec
.Lzero_tail:
    cmpq    %r12, %rdi
    jge     .Lzero_done
.Lzero_scalar:
    vmovsd  %xmm0, (%r14, %rdi, 8)
    incq    %rdi
    cmpq    %r12, %rdi
    jl      .Lzero_scalar
.Lzero_done:

    # Outer loop over rows (n iterations)
    testq   %rsi, %rsi
    jz      .Lend_rows
.Lrow_loop:
    # Load r[i] and broadcast to ymm4
    vmovsd  (%r10), %xmm1
    vbroadcastsd %xmm1, %ymm4

    # qi accumulator (vector)
    vxorpd  %ymm3, %ymm3, %ymm3

    # Inner loop over columns (vectorized by 4)
    xorq    %rdi, %rdi
    cmpq    $4, %r12
    jl      .Linner_scalar_start
.Linner_vec:
    vmovupd (%rbp, %rdi, 8), %ymm0          # load A[i][j..j+3]
    vmovupd (%r13, %rdi, 8), %ymm1          # load p[j..j+3]
    vmulpd  %ymm1, %ymm0, %ymm2             # A * p
    vaddpd  %ymm2, %ymm3, %ymm3             # accumulate qi

    vmulpd  %ymm4, %ymm0, %ymm5             # r_i * A
    vmovupd (%r14, %rdi, 8), %ymm6          # load s[j..j+3]
    vaddpd  %ymm5, %ymm6, %ymm6             # s += r_i * A
    vmovupd %ymm6, (%r14, %rdi, 8)          # store s

    addq    $4, %rdi
    cmpq    %r12, %rdi
    jl      .Linner_vec

.Linner_scalar_start:
    # Scalar tail accumulator for qi
    vxorpd  %xmm7, %xmm7, %xmm7
.Linner_scalar:
    cmpq    %r12, %rdi
    jge     .Linner_done
    vmovsd  (%rbp, %rdi, 8), %xmm0          # aij
    vmovsd  (%r13, %rdi, 8), %xmm1          # p[j]
    vmulsd  %xmm1, %xmm0, %xmm2             # aij * p[j]
    vaddsd  %xmm2, %xmm7, %xmm7             # scalar qi tail

    vmulsd  %xmm4, %xmm0, %xmm2             # r_i * aij
    vmovsd  (%r14, %rdi, 8), %xmm5          # s[j]
    vaddsd  %xmm2, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14, %rdi, 8)          # store s[j]

    incq    %rdi
    jmp     .Linner_scalar

.Linner_done:
    # Reduce vector qi accumulator (ymm3) to scalar
    vextractf128 $1, %ymm3, %xmm2
    vaddpd  %xmm2, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3             # sum in low 64 bits of xmm3
    vaddsd  %xmm7, %xmm3, %xmm3             # add scalar tail
    vmovsd  %xmm3, (%r11)                   # store q[i]

    # Advance pointers for next row
    addq    $8, %r11                        # q++
    addq    $8, %r10                        # r++
    leaq    (%rbp, %r12, 8), %rbp           # A += m * 8 (next row)

    decq    %rsi
    jnz     .Lrow_loop

.Lend_rows:
    # Restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
