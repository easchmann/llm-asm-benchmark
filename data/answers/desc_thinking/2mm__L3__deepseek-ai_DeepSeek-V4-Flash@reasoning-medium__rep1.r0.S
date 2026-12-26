.section .text
.globl mm2
.type mm2, @function
mm2:
    // Prologue: save callee-saved registers
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Save dimensions in callee-saved registers
    movq %rdi, %r12          // ni
    movq %rsi, %r13          // nj
    movq %rdx, %r14          // nk
    movq %rcx, %r15          // nl

    // Save alpha and beta in xmm8, xmm9
    movsd %xmm0, %xmm8       // alpha
    movsd %xmm1, %xmm9       // beta

    // Load B from stack (argument 7)
    movq 16(%rbp), %rdi      // B

    // Compute tmp = A * B
    xorl %ebx, %ebx                    // i = 0
    movq %r13, %rcx
    shlq $3, %rcx                      // rcx = nj * 8 (step for B)

.L1_i_loop:
    cmpq %r12, %rbx
    jge .L1_done

    // A_row = A + i*nk
    movq %rbx, %rax
    imulq %r14, %rax
    leaq (%r9, %rax, 8), %r10

    // tmp_row = tmp + i*nj
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r8, %rax, 8), %r11

    xorl %esi, %esi                    // j = 0
.L1_j_loop:
    cmpq %r13, %rsi
    jge .L1_j_done

    xorpd %xmm2, %xmm2                 // sum = 0
    leaq (%rdi, %rsi, 8), %rax         // B_ptr = B + j*8

    xorl %edx, %edx                    // k = 0
.L1_k_loop:
    cmpq %r14, %rdx
    jge .L1_k_done

    movsd (%r10, %rdx, 8), %xmm3       // A[i][k]
    movsd (%rax), %xmm4                // B[k][j]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2

    addq %rcx, %rax                    // B_ptr advances to next row, same column
    incq %rdx
    jmp .L1_k_loop

.L1_k_done:
    // Store tmp[i][j]
    leaq (%r11, %rsi, 8), %rax
    movsd %xmm2, (%rax)

    incq %rsi
    jmp .L1_j_loop

.L1_j_done:
    incq %rbx
    jmp .L1_i_loop

.L1_done:

    // Now compute D = alpha * (tmp * C) + beta * D
    movq 24(%rbp), %rdi                // C
    movq 32(%rbp), %r9                 // D

    // step for C: nl*8
    movq %r15, %rcx
    shlq $3, %rcx

    xorl %ebx, %ebx                    // i = 0
.L2_i_loop:
    cmpq %r12, %rbx
    jge .L2_done

    // tmp_row = tmp + i*nj
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r8, %rax, 8), %r10

    // D_row = D + i*nl
    movq %rbx, %rax
    imulq %r15, %rax
    leaq (%r9, %rax, 8), %r11

    xorl %esi, %esi                    // l = 0
.L2_l_loop:
    cmpq %r15, %rsi
    jge .L2_l_done

    xorpd %xmm2, %xmm2                 // sum = 0
    leaq (%rdi, %rsi, 8), %rax         // C_ptr = C + l*8

    xorl %edx, %edx                    // j = 0
.L2_j_loop:
    cmpq %r13, %rdx
    jge .L2_j_done

    movsd (%r10, %rdx, 8), %xmm3       // tmp[i][j]
    movsd (%rax), %xmm4                // C[j][l]
    mulsd %xmm3, %xmm4
    addsd %xmm4, %xmm2

    addq %rcx, %rax                    // C_ptr advances to next row, same column
    incq %rdx
    jmp .L2_j_loop

.L2_j_done:
    mulsd %xmm8, %xmm2                 // alpha * sum

    // Load D[i][l]
    leaq (%r11, %rsi, 8), %rax
    movsd (%rax), %xmm3
    mulsd %xmm9, %xmm3                 // beta * D
    addsd %xmm3, %xmm2

    movsd %xmm2, (%rax)                // store back to D[i][l]

    incq %rsi
    jmp .L2_l_loop

.L2_l_done:
    incq %rbx
    jmp .L2_i_loop

.L2_done:

    // Epilogue: restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm2, .-mm2
