    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save xmm6 (callee-saved SSE register)
    subq    $8, %rsp
    vmovsd  %xmm6, (%rsp)

    # r12 = m, r13 = n, r14 = A, r15 = B
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15

    # Keep alpha in xmm6
    vmovsd  %xmm0, %xmm6

    # j = 0
    xorl    %ebx, %ebx

.L_col_loop:
    cmpq    %r13, %rbx
    jge     .L_done

    # for i = m-1 downto 0
    movq    %r12, %rax
    decq    %rax                    # i = m-1

.L_row_loop:
    cmpq    $0, %rax
    jl      .L_next_col

    # Compute B[i][j] offset = i*n + j
    movq    %rax, %rcx
    imulq   %r13, %rcx
    addq    %rbx, %rcx
    leaq    (%r15,%rcx,8), %r8      # r8 = &B[i][j]

    # Load alpha * B[i][j]
    vmovsd  (%r8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0     # xmm0 = alpha * B[i][j]

    # Inner loop over k = i+1 .. m-1
    movq    %rax, %rcx
    incq    %rcx                    # k = i+1

.L_inner_loop:
    cmpq    %r12, %rcx
    jge     .L_inner_done

    # Compute A[k][i] offset = k*m + i
    movq    %rcx, %rdx
    imulq   %r12, %rdx
    addq    %rax, %rdx
    leaq    (%r14,%rdx,8), %r9      # r9 = &A[k][i]

    # Compute B[k][j] offset = k*n + j
    movq    %rcx, %rdx
    imulq   %r13, %rdx
    addq    %rbx, %rdx
    leaq    (%r15,%rdx,8), %r10     # r10 = &B[k][j]

    # acc += alpha * A[k][i] * B[k][j]
    vmovsd  (%r9), %xmm1
    vmulsd  %xmm6, %xmm1, %xmm1
    vmovsd  (%r10), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %rcx
    jmp     .L_inner_loop

.L_inner_done:
    # Store result back to B[i][j]
    vmovsd  %xmm0, (%r8)

    decq    %rax
    jmp     .L_row_loop

.L_next_col:
    incq    %rbx
    jmp     .L_col_loop

.L_done:
    # Restore xmm6
    vmovsd  (%rsp), %xmm6
    addq    $8, %rsp

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size trmm, .-trmm
