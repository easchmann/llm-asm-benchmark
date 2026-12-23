.att_syntax
.globl heat3d
.text

heat3d:
    # Save callee-saved registers
    push %rbp
    movq %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # Save arguments
    movq %rdi, %r12          # tsteps
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %r15          # B

    # rbx = n*n
    movq %r13, %rax
    imulq %r13, %rax
    movq %rax, %rbx

    # rbp = n-2 (valid interior bound)
    leaq -2(%r13), %rbp

    # Load 0.125 into %xmm8
    leaq .Lc_125(%rip), %rax
    movsd (%rax), %xmm8

.Ltstep_loop:
    # ============ First pass: B from A ============
    movq $1, %r8             # i = 1
.L1_i_loop:
    cmp %rbp, %r8
    jg .L1_i_end
    # i*a*n*n offset
    movq %r8, %rax
    imulq %rbx, %rax
    movq %rax, %r11          # i_part = i*n*n

    movq $1, %r9             # j = 1
.L1_j_loop:
    cmp %rbp, %r9
    jg .L1_j_end
    # j*n + i_part
    movq %r9, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movq %rax, %rcx          # ij_part = i*n*n + j*n

    movq $1, %r10            # k = 1
.L1_k_loop:
    cmp %rbp, %r10
    jg .L1_k_end

    # idx = ij_part + k
    movq %rcx, %rax
    addq %r10, %rax
    movq %rax, %rdx          # save idx

    # Address of A[idx]
    movq %r14, %rdi
    addq %rdx, %rdi          # rdi = &A[idx]

    # Load A center
    movsd (%rdi), %xmm0

    # A[i+1][j][k]
    movq %rdi, %rax
    addq %rbx, %rax
    movsd (%rax), %xmm1

    # A[i-1][j][k]
    movq %rdi, %rax
    subq %rbx, %rax
    movsd (%rax), %xmm2

    # A[i][j+1][k]
    movq %rdi, %rax
    addq %r13, %rax
    movsd (%rax), %xmm3

    # A[i][j-1][k]
    movq %rdi, %rax
    subq %r13, %rax
    movsd (%rax), %xmm4

    # A[i][j][k+1] and A[i][j][k-1]
    movsd 1(%rdi), %xmm5
    movsd -1(%rdi), %xmm6

    # Compute: 2*A
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7

    # diff_i = A[i+1] - 2*A + A[i-1]
    movsd %xmm1, %xmm9
    subsd %xmm7, %xmm9
    addsd %xmm2, %xmm9

    # diff_j = A[j+1] - 2*A + A[j-1]
    movsd %xmm3, %xmm10
    subsd %xmm7, %xmm10
    addsd %xmm4, %xmm10

    # diff_k = A[k+1] - 2*A + A[k-1]
    movsd %xmm5, %xmm11
    subsd %xmm7, %xmm11
    addsd %xmm6, %xmm11

    # sum_diff = diff_i + diff_j + diff_k
    addsd %xmm10, %xmm9
    addsd %xmm11, %xmm9

    # result = A + 0.125 * sum_diff
    mulsd %xmm8, %xmm9
    addsd %xmm0, %xmm9

    # Store to B[idx]
    movq %r15, %rax
    addq %rdx, %rax
    movsd %xmm9, (%rax)

    incq %r10
    jmp .L1_k_loop
.L1_k_end:
    incq %r9
    jmp .L1_j_loop
.L1_j_end:
    incq %r8
    jmp .L1_i_loop
.L1_i_end:

    # ============ Second pass: A from B ============
    movq $1, %r8             # i = 1
.L2_i_loop:
    cmp %rbp, %r8
    jg .L2_i_end
    movq %r8, %rax
    imulq %rbx, %rax
    movq %rax, %r11          # i_part

    movq $1, %r9             # j = 1
.L2_j_loop:
    cmp %rbp, %r9
    jg .L2_j_end
    movq %r9, %rax
    imulq %r13, %rax
    addq %r11, %rax
    movq %rax, %rcx          # ij_part

    movq $1, %r10            # k = 1
.L2_k_loop:
    cmp %rbp, %r10
    jg .L2_k_end

    movq %rcx, %rax
    addq %r10, %rax
    movq %rax, %rdx          # idx

    # Address of B[idx]
    movq %r15, %rdi
    addq %rdx, %rdi

    # Load B center
    movsd (%rdi), %xmm0

    # B[i+1][j][k]
    movq %rdi, %rax
    addq %rbx, %rax
    movsd (%rax), %xmm1

    # B[i-1][j][k]
    movq %rdi, %rax
    subq %rbx, %rax
    movsd (%rax), %xmm2

    # B[i][j+1][k]
    movq %rdi, %rax
    addq %r13, %rax
    movsd (%rax), %xmm3

    # B[i][j-1][k]
    movq %rdi, %rax
    subq %r13, %rax
    movsd (%rax), %xmm4

    # B[i][j][k+1] and B[i][j][k-1]
    movsd 1(%rdi), %xmm5
    movsd -1(%rdi), %xmm6

    # Compute 2*B
    movsd %xmm0, %xmm7
    addsd %xmm0, %xmm7

    # diff_i
    movsd %xmm1, %xmm9
    subsd %xmm7, %xmm9
    addsd %xmm2, %xmm9

    # diff_j
    movsd %xmm3, %xmm10
    subsd %xmm7, %xmm10
    addsd %xmm4, %xmm10

    # diff_k
    movsd %xmm5, %xmm11
    subsd %xmm7, %xmm11
    addsd %xmm6, %xmm11

    # sum_diff
    addsd %xmm10, %xmm9
    addsd %xmm11, %xmm9

    # result = B + 0.125 * sum_diff
    mulsd %xmm8, %xmm9
    addsd %xmm0, %xmm9

    # Store to A[idx]
    movq %r14, %rax
    addq %rdx, %rax
    movsd %xmm9, (%rax)

    incq %r10
    jmp .L2_k_loop
.L2_k_end:
    incq %r9
    jmp .L2_j_loop
.L2_j_end:
    incq %r8
    jmp .L2_i_loop
.L2_i_end:

    # Decrement tsteps and loop
    decq %r12
    jnz .Ltstep_loop

    # Restore callee-saved registers
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.Lc_125:
    .double 0.125
