.globl gemm
.type gemm, @function

.text
gemm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments:
    # rdi = ni
    # rsi = nj
    # rdx = nk
    # xmm0 = alpha
    # xmm1 = beta
    # rcx = C
    # r8  = A
    # r9  = B

    # Copy dimensions to callee-saved registers
    movq %rdi, %rbx          # rbx = ni
    movq %rsi, %r12          # r12 = nj
    movq %rdx, %r13          # r13 = nk

    # Save alpha and beta to stack (XMM registers are caller-saved, but we need them across loops)
    subq $16, %rsp
    movsd %xmm0, (%rsp)      # store alpha
    movsd %xmm1, 8(%rsp)     # store beta

    # Loop counters
    xorl %r14d, %r14d        # i = 0

.Louter_i:
    cmpq %rbx, %r14
    jge .Ldone

    # Compute A_row = A + i*nk*8
    movq %r8, %rax           # rax = A base
    imulq %r13, %r14, %rdx   # rdx = i * nk
    leaq (%rax,%rdx,8), %rdi # rdi = A_row (saved for this i)

    # Compute C_row = C + i*nj*8
    movq %rcx, %rsi          # rsi = C base
    imulq %r12, %r14, %rdx   # rdx = i * nj
    leaq (%rsi,%rdx,8), %rsi # rsi = C_row (saved for this i)

    xorl %r15d, %r15d        # j = 0

.Lmiddle_j:
    cmpq %r12, %r15
    jge .Lnext_i

    # Prepare B column base = B + j*8
    leaq (%r9,%r15,8), %r10  # r10 = B_col_base (moving pointer for B column)

    # Initialize scalar accumulator sum = 0.0
    xorpd %xmm2, %xmm2       # xmm2 = 0.0 (scalar sum)

    # k = 0
    xorl %r11d, %r11d        # r11 = k

    # Vector loop: process 4 k's at a time
    movq %r13, %rcx          # rcx = nk
    subq $3, %rcx            # rcx = nk - 3
    testq %rcx, %rcx
    jle .Lscalar_tail        # if nk <= 3, skip vector loop

    # Initialize vector accumulator to zero
    vxorpd %ymm3, %ymm3, %ymm3

.Lvec_loop:
    cmpq %r11, %rcx          # compare k with (nk-3)
    jge .Lvec_done           # if k >= nk-3, finish vector loop

    # Load 4 doubles from A: A[i][k:k+3]
    movq %rdi, %rax          # rax = A_row
    leaq (%rax,%r11,8), %rax # rax = A_row + k*8
    vmovupd (%rax), %ymm0

    # Load scalar B[k][j] and broadcast to ymm1
    # B address = B_col_base + k*nj*8
    movq %r10, %rdx          # rdx = B_col_base
    imulq %r12, %r11, %rax   # rax = k * nj
    leaq (%rdx,%rax,8), %rdx # rdx = B_col_base + k*nj*8
    vbroadcastsd (%rdx), %ymm1

    # Fused multiply-accumulate: ymm3 += ymm0 * ymm1
    vfmadd231pd %ymm0, %ymm1, %ymm3

    addq $4, %r11
    jmp .Lvec_loop

.Lvec_done:
    # Horizontal sum of ymm3 -> scalar in xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd %xmm4, %xmm3, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm5
    vmovsd %xmm5, %xmm2      # xmm2 = scalar sum from vector part

.Lscalar_tail:
    # Tail loop: handle remaining k
    cmpq %r13, %r11          # k < nk ?
    jge .Lupdate

.Ltail_loop:
    # Load a = A[i][k]
    movq %rdi, %rax
    leaq (%rax,%r11,8), %rax # rax = &A[i][k]

    # Load b = B[k][j]
    movq %r10, %rdx
    imulq %r12, %r11, %rcx   # rcx = k * nj
    leaq (%rdx,%rcx,8), %rdx # rdx = &B[k][j]

    movsd (%rax), %xmm0      # xmm0 = a
    movsd (%rdx), %xmm1      # xmm1 = b
    mulsd %xmm1, %xmm0       # xmm0 = a*b
    addsd %xmm0, %xmm2       # sum += a*b

    incq %r11
    cmpq %r13, %r11
    jl .Ltail_loop

.Lupdate:
    # Compute C[i][j] = beta * C[i][j] + alpha * sum
    # Load C[i][j]
    movq %rsi, %rax          # rax = C_row
    leaq (%rax,%r15,8), %rax # rax = &C[i][j]
    movsd (%rax), %xmm3      # xmm3 = C_old

    # Load beta from stack
    movsd 8(%rsp), %xmm4     # xmm4 = beta
    mulsd %xmm3, %xmm4       # xmm4 = beta * C_old

    # Load alpha from stack
    movsd (%rsp), %xmm5      # xmm5 = alpha
    mulsd %xmm2, %xmm5       # xmm5 = alpha * sum

    addsd %xmm5, %xmm4       # xmm4 = result
    movsd %xmm4, (%rax)      # store to C[i][j]

    # Increment j
    incq %r15
    jmp .Lmiddle_j

.Lnext_i:
    # Increment i
    incq %r14
    jmp .Louter_i

.Ldone:
    # Restore stack and callee-saved registers
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size gemm, .-gemm
