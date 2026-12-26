.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %r12          # n
    movsd   %xmm0, %xmm2        # alpha
    movsd   %xmm1, %xmm3        # beta
    movq    %rsi, %r13          # A
    movq    %rdx, %r14          # B
    movq    %rcx, %r15          # tmp
    # x in %r8, y in %r9 (caller-saved, keep there)

    xorq    %rbx, %rbx          # i = 0

.outer_loop:
    cmpq    %rbx, %r12
    jge     .outer_done

    # Compute byte offset for row i: i * n * 8
    movq    %rbx, %rax
    imulq   %r12, %rax          # rax = i * n
    salq    $3, %rax            # rax = i * n * 8

    # Row pointers for A and B
    leaq    (%r13, %rax), %rsi  # A_row
    leaq    (%r14, %rax), %rdx  # B_row

    # Pointers for tmp[i] and y[i]
    leaq    (%r15, %rbx, 8), %rcx   # &tmp[i]
    leaq    (%r9, %rbx, 8), %rdi    # &y[i]

    # Zero vector accumulators
    vxorpd  %ymm4, %ymm4, %ymm4   # tmp vector accumulator
    vxorpd  %ymm5, %ymm5, %ymm5   # y vector accumulator
    # Zero scalar accumulators (will be overwritten by horizontal sum if vector loop runs)
    vxorpd  %xmm6, %xmm6, %xmm6   # tmp scalar accumulator
    vxorpd  %xmm7, %xmm7, %xmm7   # y scalar accumulator

    # Vectorized inner loop (process 4 doubles per iteration)
    xorq    %rbp, %rbp            # j = 0
    movq    %r12, %rax
    andq    $-4, %rax             # n_vector_limit = n & ~3
    testq   %rax, %rax
    jz      .scalar_loop          # skip vector loop if n < 4

.vector_loop:
    # Load 4 elements from x, A_row, B_row
    vmovupd (%r8, %rbp, 8), %ymm0     # x[j:j+3]
    vmovupd (%rsi, %rbp, 8), %ymm1    # A_row[j:j+3]
    vmovupd (%rdx, %rbp, 8), %ymm2    # B_row[j:j+3]

    # tmp_acc += A * x
    vmulpd  %ymm1, %ymm0, %ymm6
    vaddpd  %ymm6, %ymm4, %ymm4

    # y_acc += B * x
    vmulpd  %ymm2, %ymm0, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5

    addq    $4, %rbp
    cmpq    %rbp, %rax
    jne     .vector_loop

    # Horizontal sum of ymm4 -> xmm6 (tmp)
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm4, %xmm6, %xmm6
    vhaddpd %xmm6, %xmm6, %xmm6

    # Horizontal sum of ymm5 -> xmm7 (y)
    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm5, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7

.scalar_loop:
    cmpq    %rbp, %r12
    jle     .scalar_done

    # Load scalar elements
    vmovsd  (%r8, %rbp, 8), %xmm0     # x[j]
    vmovsd  (%rsi, %rbp, 8), %xmm1    # A_row[j]
    vmovsd  (%rdx, %rbp, 8), %xmm2    # B_row[j]

    # tmp += A * x
    vmulsd  %xmm1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm6, %xmm6

    # y += B * x
    vmulsd  %xmm2, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm7, %xmm7

    incq    %rbp
    jmp     .scalar_loop

.scalar_done:
    # xmm6 = tmp_i, xmm7 = y_i
    # Store tmp[i] = tmp_i
    vmovsd  %xmm6, (%rcx)

    # y[i] = alpha * tmp_i + beta * y_i
    vmulsd  %xmm2, %xmm6, %xmm6       # alpha * tmp_i
    vmulsd  %xmm3, %xmm7, %xmm7       # beta * y_i
    vaddsd  %xmm7, %xmm6, %xmm6       # alpha*tmp_i + beta*y_i
    vmovsd  %xmm6, (%rdi)             # store y[i]

    # Next i
    incq    %rbx
    jmp     .outer_loop

.outer_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
