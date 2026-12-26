    .text
    .globl atax

atax:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %rbp          # rbp = m
    movq    %rsi, %rbx          # rbx = n
    # rdx = A, rcx = x, r8 = y, r9 = tmp (unchanged)

    # Phase 1: Compute tmp = A * x (length m)
    xorl    %r12d, %r12d        # i = 0
phase1_outer:
    cmpq    %rbp, %r12          # while i < m
    jge     phase2_start

    # Initialize accumulator to 0.0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Row pointer r14 = A + i*n*8
    movq    %rdx, %r14          # r14 = A
    movq    %r12, %rax
    imulq   %rbx, %rax          # rax = i*n
    shlq    $3, %rax            # rax = i*n*8
    addq    %rax, %r14          # r14 = row pointer

    # x pointer r15 = x
    movq    %rcx, %r15

    # Inner loop index j in r13
    xorl    %r13d, %r13d        # j = 0

phase1_inner:
    cmpq    %rbx, %r13          # while j < n
    jge     phase1_row_done

    # Check if we can do 4 doubles at once (j+4 <= n)
    leaq    4(%r13), %rax
    cmpq    %rbx, %rax
    jg      phase1_scalar

    # Vector: 4 doubles
    vmovupd (%r14,%r13,8), %ymm1
    vmovupd (%r15,%r13,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r13
    jmp     phase1_inner

phase1_scalar:
    # Process remaining 1-3 scalars
phase1_scalar_loop:
    cmpq    %rbx, %r13
    jge     phase1_row_done

    vmovsd  (%r14,%r13,8), %xmm1
    vmovsd  (%r15,%r13,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r13
    jmp     phase1_scalar_loop

phase1_row_done:
    # Store tmp[i] = accumulator (low 64 bits of ymm0)
    vmovsd  %xmm0, (%r9,%r12,8)
    incq    %r12
    jmp     phase1_outer

phase2_start:
    # Phase 2: Compute y = A^T * tmp (length n)
    xorl    %r12d, %r12d        # j = 0
phase2_loop_j:
    cmpq    %rbx, %r12          # while j < n
    jge     done

    # Initialize accumulator to 0
    vxorpd  %xmm0, %xmm0, %xmm0

    # Column pointer: A + j*8
    movq    %rdx, %r14          # r14 = A
    movq    %r12, %rax
    shlq    $3, %rax            # rax = j*8
    addq    %rax, %r14          # r14 = A + j*8

    # tmp pointer
    movq    %r9, %r15

    # Inner loop index i in r13
    xorl    %r13d, %r13d        # i = 0

phase2_inner:
    cmpq    %rbp, %r13          # while i < m
    jge     phase2_store

    # Load A[i*n + j] and tmp[i]
    vmovsd  (%r14), %xmm1       # A[i*n + j]
    vmovsd  (%r15), %xmm2       # tmp[i]
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Advance: r14 += n*8 (stride between rows)
    movq    %rbx, %rax
    shlq    $3, %rax            # rax = n*8
    addq    %rax, %r14
    addq    $8, %r15            # next tmp element
    incq    %r13
    jmp     phase2_inner

phase2_store:
    # Store y[j] = accumulator
    vmovsd  %xmm0, (%r8,%r12,8)
    incq    %r12
    jmp     phase2_loop_j

done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
