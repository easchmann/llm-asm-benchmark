    .text
    .globl syrk
    .type syrk, @function
syrk:
    # System V calling convention:
    # rdi = n
    # rsi = m
    # r8  = C (double *)
    # r9  = A (const double *)
    # xmm0 = alpha
    # xmm1 = beta

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r11
    pushq %r10

    # Save alpha and beta to stack
    subq $16, %rsp
    movsd %xmm0, 0(%rsp)   # [rsp+0] = alpha
    movsd %xmm1, 8(%rsp)   # [rsp+8] = beta

    # Setup registers
    movq %rdi, %r12       # r12 = n
    movq %rsi, %r13       # r13 = m
    movq %r8, %r14        # r14 = C
    movq %r9, %r15        # r15 = A

    xorq %rbx, %rbx       # i = 0 (outer loop)

.Louter_loop:
    # i = rbx
    # Compute A_row_i pointer: A + i*m
    imulq %r13, %rbx, %rax
    leaq (%r15,%rax,8), %rax    # rax = &A[i][0]

    # Compute C_row_i pointer: C + i*n
    imulq %r12, %rbx, %rcx
    leaq (%r14,%rcx,8), %rcx    # rcx = &C[i][0]

    xorq %r11, %r11       # j = 0 (mid loop)

.Lmid_loop:
    # j = r11
    # Compute A_row_j pointer: A + j*m
    imulq %r13, %r11, %rdx
    leaq (%r15,%rdx,8), %rdx    # rdx = &A[j][0]

    # Dot product: sum_{k=0}^{m-1} A[i][k] * A[j][k]
    xorq %r10, %r10       # k = 0
    movq %r13, %r8        # r8 = m

    xorpd %xmm0, %xmm0    # accumulator = 0.0

.Linner_loop:
    cmpq %r8, %r10
    jge .Linner_done

    # Load A[i][k] and A[j][k]
    movsd (%rax,%r10,8), %xmm2
    movsd (%rdx,%r10,8), %xmm3

    # Multiply and add to accumulator
    mulsd %xmm3, %xmm2
    addsd %xmm2, %xmm0

    incq %r10
    jmp .Linner_loop

.Linner_done:
    # C[i][j] = alpha * dot + beta * C[i][j]
    # C[i][j] is at rcx + j*8
    leaq (%rcx,%r11,8), %rax    # rax = &C[i][j]

    # Load alpha
    movsd 0(%rsp), %xmm2
    # Load beta
    movsd 8(%rsp), %xmm3

    # alpha * dot
    mulsd %xmm0, %xmm2          # xmm2 = alpha * dot

    # Load current C[i][j]
    movsd (%rax), %xmm4
    # beta * C[i][j]
    mulsd %xmm4, %xmm3          # xmm3 = beta * C[i][j]

    # Sum
    addsd %xmm3, %xmm2          # xmm2 = alpha*dot + beta*C[i][j]

    # Store back
    movsd %xmm2, (%rax)

    # Next j
    incq %r11
    cmpq %rbx, %r11
    jle .Lmid_loop

    # Next i
    incq %rbx
    cmpq %r12, %rbx
    jl .Louter_loop

    # Epilogue
    addq $16, %rsp
    popq %r10
    popq %r11
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
    .size syrk, .-syrk
