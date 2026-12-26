	.text
	.globl gemm
	.type gemm, @function

gemm:
    # System V calling convention for x86-64:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %xmm0 = alpha
    # %xmm1 = beta
    # %r8  = C
    # %r9  = A
    # %r10 = B

    # Save callee-saved registers
    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp           # extra space for alpha/beta

    # Set up registers:
    # r14 = ni
    # r15 = nj
    # rbx = nk
    # r12 = A
    # r13 = C
    # r11 = B (use r11 since r10 is B pointer, but we'll use r11 to keep r10 free)
    
    mov    %rdi, %r14       # ni
    mov    %rsi, %r15       # nj
    mov    %rdx, %rbx       # nk
    mov    %r9,  %r12       # A
    mov    %r8,  %r13       # C
    mov    %r10, %r11       # B

    # Save alpha and beta to stack
    movsd  %xmm0, -8(%rsp)   # alpha
    movsd  %xmm1, -16(%rsp)  # beta

    # Main loop: for i = 0 to ni-1
    xor    %rax, %rax        # i = 0

.Louter:
    cmp    %r14, %rax
    jge    .Ldone

    # rax = i
    # Compute pointer to row i of C: C + i * nj * 8
    mov    %r15, %rcx        # rcx = nj
    imul   %rax, %rcx        # rcx = i * nj
    lea    (%r13, %rcx, 8), %rdi  # rdi = &C[i][0]

    # Scale C[i][j] by beta for all j
    xor    %rcx, %rcx        # j = 0
.Lscale_c:
    cmp    %r15, %rcx
    jge    .Lscale_c_done
    movsd  (%rdi, %rcx, 8), %xmm2
    mulsd  -16(%rsp), %xmm2
    movsd  %xmm2, (%rdi, %rcx, 8)
    inc    %rcx
    jmp    .Lscale_c
.Lscale_c_done:

    # Compute pointer to row i of A: A + i * nk * 8
    mov    %rbx, %rcx        # rcx = nk
    imul   %rax, %rcx        # rcx = i * nk
    lea    (%r12, %rcx, 8), %rsi  # rsi = &A[i][0]

    # Now for each k from 0 to nk-1:
    #   for each j from 0 to nj-1:
    #     C[i][j] += alpha * A[i][k] * B[k][j]
    xor    %rax, %rax        # k = 0

.Lk_loop:
    cmp    %rbx, %rax
    jge    .Lk_loop_done

    # rax = k
    # Load A[i][k]
    movsd  (%rsi, %rax, 8), %xmm3          # xmm3 = A[i][k]

    # Compute B[k][j] base: B + k * nj * 8
    mov    %r15, %rcx              # rcx = nj
    imul   %rax, %rcx              # rcx = k * nj
    lea    (%r11, %rcx, 8), %rdx      # rdx = &B[k][0]

    # For each j from 0 to nj-1:
    xor    %rcx, %rcx              # j = 0
.Lj_loop:
    cmp    %r15, %rcx
    jge    .Lj_loop_done

    # rcx = j
    # Load B[k][j]
    movsd  (%rdx, %rcx, 8), %xmm4           # xmm4 = B[k][j]

    # Compute A[i][k] * B[k][j] * alpha
    mulsd  %xmm3, %xmm4            # xmm4 = A[i][k] * B[k][j]
    mulsd  -8(%rsp), %xmm4         # xmm4 = alpha * A[i][k] * B[k][j]

    # Add to C[i][j]
    movsd  (%rdi, %rcx, 8), %xmm5           # xmm5 = C[i][j]
    addsd  %xmm4, %xmm5            # xmm5 += alpha * A[i][k] * B[k][j]
    movsd  %xmm5, (%rdi, %rcx, 8)           # C[i][j] = xmm5

    inc    %rcx
    jmp    .Lj_loop
.Lj_loop_done:

    inc    %rax
    jmp    .Lk_loop
.Lk_loop_done:

    inc    %rax                    # i++
    jmp    .Louter

.Ldone:
    # Restore callee-saved registers
    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

	.size gemm, .-gemm

	.section .note.GNU-stack,"",@progbits
