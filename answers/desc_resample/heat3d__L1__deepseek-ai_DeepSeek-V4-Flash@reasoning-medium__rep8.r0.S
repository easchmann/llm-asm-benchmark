    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $16, %rsp

    # Store arguments
    movq %rdi, %r12            # tsteps
    movq %rsi, %r13            # n
    movq %rdx, %r14            # A
    movq %rcx, %r15            # B

    # Compute n2 = n*n, n2_bytes = n2*8, n_bytes = n*8
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %r11            # n2
    leaq (,%r11,8), %rbp       # n2_bytes
    leaq (,%r13,8), %rbx       # n_bytes

    # Load constants
    movsd .LC0(%rip), %xmm15   # 0.125
    movsd .LC1(%rip), %xmm14   # 0.25

    # If tsteps <= 0, exit
    testq %r12, %r12
    jle .Ldone

.Louter_loop:
    # Pass 1: compute B from A
    movq $1, %r8               # i = 1
    leaq -1(%r13), %rax        # n-1
    jmp .Lpass1_i_check
.Lpass1_i_start:
    # i*n2 offset stored in local at -8(%rbp)
    movq %r8, %rcx
    imulq %r11, %rcx
    movq %rcx, -8(%rbp)

    movq $1, %r9               # j = 1
    leaq -1(%r13), %rdi        # n-1
    jmp .Lpass1_j_check
.Lpass1_j_start:
    # Load offset_i (i*n2)
    movq -8(%rbp), %rdx

    # rcx = offset_i + j*n   (elements)
    movq %r9, %rcx
    imulq %r13, %rcx
    addq %rdx, %rcx
    shlq $3, %rcx              # ×8 to bytes

    # rsi = A + rcx   (center pointer)
    movq %r14, %rsi
    addq %rcx, %rsi

    # rdi = B + rcx   (destination pointer)
    movq %r15, %rdi
    addq %rcx, %rdi

    # k loop
    movq $1, %r10              # k = 1
    leaq -1(%r13), %rax        # n-1
    jmp .Lpass1_k_check
.Lpass1_k_start:
    # B = 0.25*A + 0.125*(sum of six neighbours)
    movsd (%rsi), %xmm0        # A[i][j][k]
    movsd (%rsi,%rbp), %xmm1   # A[i+1][j][k]
    movq %rsi, %rdx
    subq %rbp, %rdx
    addsd (%rdx), %xmm1        # + A[i-1][j][k]
    addsd (%rsi,%rbx), %xmm1   # + A[i][j+1][k]
    movq %rsi, %rdx
    subq %rbx, %rdx
    addsd (%rdx), %xmm1        # + A[i][j-1][k]
    addsd 8(%rsi), %xmm1       # + A[i][j][k+1]
    addsd -8(%rsi), %xmm1      # + A[i][j][k-1]

    mulsd %xmm14, %xmm0        # 0.25 * A
    mulsd %xmm15, %xmm1        # 0.125 * sum
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)        # store to B

    addq $8, %rsi              # move to next k
    addq $8, %rdi
    incq %r10
.Lpass1_k_check:
    cmpq %rax, %r10
    jl .Lpass1_k_start

    incq %r9                   # j++
.Lpass1_j_check:
    cmpq %rdi, %r9
    jl .Lpass1_j_start

    incq %r8                   # i++
.Lpass1_i_check:
    cmpq %rax, %r8
    jl .Lpass1_i_start

    # Pass 2: compute A from B
    movq $1, %r8               # i = 1
    leaq -1(%r13), %rax        # n-1
    jmp .Lpass2_i_check
.Lpass2_i_start:
    movq %r8, %rcx
    imulq %r11, %rcx
    movq %rcx, -8(%rbp)

    movq $1, %r9               # j = 1
    leaq -1(%r13), %rdi        # n-1
    jmp .Lpass2_j_check
.Lpass2_j_start:
    movq -8(%rbp), %rdx

    movq %r9, %rcx
    imulq %r13, %rcx
    addq %rdx, %rcx
    shlq $3, %rcx

    # rsi = B + rcx   (source pointer)
    movq %r15, %rsi
    addq %rcx, %rsi

    # rdi = A + rcx   (destination pointer)
    movq %r14, %rdi
    addq %rcx, %rdi

    # k loop
    movq $1, %r10
    leaq -1(%r13), %rax        # n-1
    jmp .Lpass2_k_check
.Lpass2_k_start:
    # A = 0.25*B + 0.125*(sum of six neighbours of B)
    movsd (%rsi), %xmm0        # B[i][j][k]
    movsd (%rsi,%rbp), %xmm1   # B[i+1][j][k]
    movq %rsi, %rdx
    subq %rbp, %rdx
    addsd (%rdx), %xmm1        # + B[i-1][j][k]
    addsd (%rsi,%rbx), %xmm1   # + B[i][j+1][k]
    movq %rsi, %rdx
    subq %rbx, %rdx
    addsd (%rdx), %xmm1        # + B[i][j-1][k]
    addsd 8(%rsi), %xmm1       # + B[i][j][k+1]
    addsd -8(%rsi), %xmm1      # + B[i][j][k-1]

    mulsd %xmm14, %xmm0        # 0.25 * B
    mulsd %xmm15, %xmm1        # 0.125 * sum
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi)        # store to A

    addq $8, %rsi
    addq $8, %rdi
    incq %r10
.Lpass2_k_check:
    cmpq %rax, %r10
    jl .Lpass2_k_start

    incq %r9
.Lpass2_j_check:
    cmpq %rdi, %r9
    jl .Lpass2_j_start

    incq %r8
.Lpass2_i_check:
    cmpq %rax, %r8
    jl .Lpass2_i_start

    # End of one tstep
    decq %r12
    jnz .Louter_loop

.Ldone:
    # Epilogue
    addq $16, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
    .align 8
.LC0:
    .double 0.125
.LC1:
    .double 0.25
    .text
    .size heat3d, .-heat3d
