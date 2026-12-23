/* heat3d implementation for x86-64 Linux, GNU assembler AT&T syntax */
.globl heat3d
.section .rodata
.align 8
.Lc_0_125:
    .double 0.125
.Lc_0_25:
    .double 0.25

.text
heat3d:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load arguments
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq %rdi, %r13        # tsteps
    movq %rsi, %r12        # n
    movq %rdx, %r14        # A
    movq %rcx, %r15        # B

    # Compute byte offsets:
    # offset_i = 8 * n * n   (difference between i+1 and i)
    # offset_j = 8 * n       (difference between j+1 and j)
    movq %r12, %rax
    imulq %r12, %rax        # n * n
    shlq $3, %rax           # n * n * 8
    movq %rax, %r8          # r8 = offset_i

    movq %r12, %rax
    shlq $3, %rax           # n * 8
    movq %rax, %r9          # r9 = offset_j

    # Load constants 0.125 and 0.25
    movsd .Lc_0_125(%rip), %xmm8
    movsd .Lc_0_25(%rip), %xmm9

    # tsteps loop
    xorq %r10, %r10         # t = 0
.Lt_loop:
    cmpq %r13, %r10
    jge .Lt_end

    # ---- Update B from A ----
    movq $1, %r11           # i = 1
.Li_b:
    # if i >= n-1 break
    leaq -1(%r12), %rax     # n-1
    cmpq %rax, %r11
    jge .Li_b_end

    # pA_i = A + i*offset_i
    movq %r11, %rax
    imulq %r8, %rax         # i*offset_i
    movq %r14, %rbp
    addq %rax, %rbp         # rbp = A + i*offset_i
    movq %r15, %rcx
    addq %rax, %rcx         # rcx = B + i*offset_i

    # j loop
    movq $1, %rdx
.Lj_b:
    leaq -1(%r12), %rax
    cmpq %rax, %rdx
    jge .Lj_b_end

    # pA_ij = pA_i + j*offset_j, pB_ij = pB_i + j*offset_j
    movq %rbp, %rsi         # pA_ij initially
    movq %rcx, %rdi         # pB_ij initially
    movq %rdx, %rax
    imulq %r9, %rax         # j*offset_j
    addq %rax, %rsi
    addq %rax, %rdi

    # Move to k=1 (skip k=0)
    addq $8, %rsi
    addq $8, %rdi

    # k loop
    movq $1, %rbx
.Lk_b:
    leaq -1(%r12), %rax
    cmpq %rax, %rbx
    jge .Lk_b_end

    # Load A[i][j][k] and neighbors
    movsd (%rsi), %xmm0     # Acurr

    # k-1 and k+1
    movsd -8(%rsi), %xmm1
    movsd 8(%rsi), %xmm2

    # j-1 and j+1
    movq %rsi, %rax
    subq %r9, %rax
    movsd (%rax), %xmm3

    movq %rsi, %rax
    addq %r9, %rax
    movsd (%rax), %xmm4

    # i-1 and i+1
    movq %rsi, %rax
    subq %r8, %rax
    movsd (%rax), %xmm5

    movq %rsi, %rax
    addq %r8, %rax
    movsd (%rax), %xmm6

    # sum = xmm1+xmm2+xmm3+xmm4+xmm5+xmm6
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    # B = 0.125*sum + 0.25*Acurr
    mulsd %xmm8, %xmm1
    mulsd %xmm9, %xmm0
    addsd %xmm0, %xmm1

    movsd %xmm1, (%rdi)     # store to B

    # advance pointers and k
    addq $8, %rsi
    addq $8, %rdi
    incq %rbx
    jmp .Lk_b
.Lk_b_end:

    incq %rdx
    jmp .Lj_b
.Lj_b_end:

    incq %r11
    jmp .Li_b
.Li_b_end:

    # ---- Update A from B (swap roles) ----
    movq $1, %r11           # i
.Li_a:
    leaq -1(%r12), %rax
    cmpq %rax, %r11
    jge .Li_a_end

    # pB_i = B + i*offset_i (read), pA_i = A + i*offset_i (write)
    movq %r11, %rax
    imulq %r8, %rax
    movq %r15, %rbp
    addq %rax, %rbp         # rbp = B + i*offset_i
    movq %r14, %rcx
    addq %rax, %rcx         # rcx = A + i*offset_i

    movq $1, %rdx           # j
.Lj_a:
    leaq -1(%r12), %rax
    cmpq %rax, %rdx
    jge .Lj_a_end

    movq %rbp, %rsi         # pB_ij
    movq %rcx, %rdi         # pA_ij
    movq %rdx, %rax
    imulq %r9, %rax
    addq %rax, %rsi
    addq %rax, %rdi

    addq $8, %rsi
    addq $8, %rdi

    movq $1, %rbx           # k
.Lk_a:
    leaq -1(%r12), %rax
    cmpq %rax, %rbx
    jge .Lk_a_end

    # Read from B, write to A
    movsd (%rsi), %xmm0     # Bcurr
    movsd -8(%rsi), %xmm1
    movsd 8(%rsi), %xmm2

    movq %rsi, %rax
    subq %r9, %rax
    movsd (%rax), %xmm3

    movq %rsi, %rax
    addq %r9, %rax
    movsd (%rax), %xmm4

    movq %rsi, %rax
    subq %r8, %rax
    movsd (%rax), %xmm5

    movq %rsi, %rax
    addq %r8, %rax
    movsd (%rax), %xmm6

    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    addsd %xmm4, %xmm1
    addsd %xmm5, %xmm1
    addsd %xmm6, %xmm1

    mulsd %xmm8, %xmm1
    mulsd %xmm9, %xmm0
    addsd %xmm0, %xmm1

    movsd %xmm1, (%rdi)     # store to A

    addq $8, %rsi
    addq $8, %rdi
    incq %rbx
    jmp .Lk_a
.Lk_a_end:

    incq %rdx
    jmp .Lj_a
.Lj_a_end:

    incq %r11
    jmp .Li_a
.Li_a_end:

    # next tstep
    incq %r10
    jmp .Lt_loop
.Lt_end:

    # restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.section .note.GNU-stack,"",@progbits
