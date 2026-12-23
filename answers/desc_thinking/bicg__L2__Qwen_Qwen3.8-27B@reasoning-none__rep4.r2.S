    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments (System V x86-64):
    # %rdi = m
    # %rsi = n
    # %rdx = A (const double *)
    # %rcx = s (double *)
    # %r8  = q (double *)
    # %r9  = p (const double *)
    # r (8th arg) is on stack at [rsp+8]

    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp          # 5 pushes (40) + 8 = 48 bytes. Entry rsp ≡ 8 (mod 16), now ≡ 0 (mod 16).

    # Load arguments into callee-saved registers
    movq    56(%rsp), %r15     # r pointer
    movq    %rdi, %r12         # m
    movq    %rsi, %r13         # n
    movq    %rdx, %rbx         # A
    movq    %rcx, %r14         # s
    # q is in %r8, p is in %r9

    # s = A^T r: s[j] = sum_i A[i*m + j] * r[i], for j = 0..m-1
    # q = A p: q[i] = sum_j A[i*m + j] * p[j], for i = 0..n-1

    # Initialize s[0..m-1] to 0
    xorpd   %xmm0, %xmm0
    xorq    %rax, %rax         # index = 0
    movq    %r12, %rcx         # count = m
    testq   %rcx, %rcx
    jz      .L_s_init_done
.L_s_init_loop:
    movsd   %xmm0, (%r14, %rax, 8)
    incq    %rax
    decq    %rcx
    jnz     .L_s_init_loop
.L_s_init_done:

    # Initialize q[0..n-1] to 0
    xorq    %rax, %rax         # index = 0
    movq    %r13, %rcx         # count = n
    testq   %rcx, %rcx
    jz      .L_q_init_done
.L_q_init_loop:
    movsd   %xmm0, (%r8, %rax, 8)
    incq    %rax
    decq    %rcx
    jnz     .L_q_init_loop
.L_q_init_done:

    # Now compute:
    # For each row i (0 to n-1):
    #   For each column j (0 to m-1):
    #     A[i*m + j] is available
    #     s[j] += A[i*m + j] * r[i]
    #     q[i] += A[i*m + j] * p[j]

    # Outer loop: i = 0 to n-1
    xorq    %rax, %rax         # i = 0
    cmpq    %r13, %rax         # if i >= n, done
    jge     .L_done

.L_outer_loop:
    # i is in %rax
    # Compute base address for row i: &A[i*m]
    movq    %rax, %rcx
    imulq   %r12, %rcx         # rcx = i * m
    leaq    (%rbx, %rcx, 8), %rdi   # rdi = &A[i*m]

    # Load r[i]
    movsd   (%r15, %rax, 8), %xmm1   # xmm1 = r[i]

    # q_acc = 0 for this row
    xorpd   %xmm2, %xmm2       # q_acc

    # Inner loop: j = 0 to m-1
    xorq    %rcx, %rcx         # j = 0
    cmpq    %r12, %rcx         # if j >= m, done
    jge     .L_inner_done

.L_inner_loop:
    # j is in %rcx
    # Load A[i*m + j]
    movsd   (%rdi, %rcx, 8), %xmm3   # xmm3 = A[i*m + j]

    # q_acc += A[i*m + j] * p[j]
    movsd   (%r9, %rcx, 8), %xmm4     # xmm4 = p[j]
    mulsd   %xmm3, %xmm4              # xmm4 = A[i*m+j] * p[j]
    addsd   %xmm4, %xmm2              # q_acc += xmm4

    # s[j] += A[i*m + j] * r[i]
    mulsd   %xmm1, %xmm3              # xmm3 = A[i*m+j] * r[i]
    movsd   (%r14, %rcx, 8), %xmm5    # xmm5 = s[j]
    addsd   %xmm3, %xmm5              # xmm5 = s[j] + xmm3
    movsd   %xmm5, (%r14, %rcx, 8)    # s[j] = xmm5

    incq    %rcx
    cmpq    %r12, %rcx
    jl      .L_inner_loop
.L_inner_done:

    # Store q[i] = q_acc
    movsd   %xmm2, (%r8, %rax, 8)

    incq    %rax
    cmpq    %r13, %rax
    jl      .L_outer_loop

.L_done:
    # Restore stack and registers
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
