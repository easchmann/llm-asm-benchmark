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

    # Store arguments in callee-saved registers for loop control
    movq    %rdi, %rbp          # rbp = m
    movq    %rsi, %rbx          # rbx = n
    # rdx = A, rcx = x, r8 = y, r9 = tmp

    # Phase 1: Compute tmp = A * x (length m)
    xorl    %r12d, %r12d        # i = 0
phase1_outer:
    cmpq    %rbp, %r12          # while i < m
    jge     phase2_start

    # Initialize accumulator to 0.0
    vxorpd  %ymm0, %ymm0, %ymm0

    # Row start: A + i*n*8
    movq    %rdx, %r14          # r14 = A
    imulq   %rbx, %r12          # r12 = i*n
    shlq    $3, %r12            # r12 = i*n*8
    addq    %r12, %r14          # r14 = A + i*n*8
    # Restore i in r12 (need original i for tmp store later)
    movq    %rbp, %r13
    subq    %r12, %r13          # not needed—we'll store separately; just track pntr

    # We'll keep i_store in r15 temporarily
    movq    %rbp, %r15          # save m
    movq    %r12, %r13          # save i*n*8 for later retrieval
    # To store tmp, we need original i. We'll use r12 as our loop index pointer.
    # Move i back to r12:
    # Currently r12 = i*n*8. We need i again.
    # Use r13 as scratch to compute i:
    movq    %rbx, %rcx          # rcx = n
    movq    %r12, %rax
    cqto
    idivq   %rcx                # rax = i (since r12 = i*n8, but we divided by n*8? Wait: r12 = i*n*8; div by n*8 gives i? Yes, but need care)
    # Actually: r12 = i*n*8, so dividing by (n*8) gives i.
    # But we lost original rdx, rcx. Let's restructure.

    # Better approach: keep i in r12, compute row pointer separately.
    # Let's restart phase1 loop with cleaner register usage.

    # Since plan is messy above, we'll implement cleanly:
    # r12 = i
    # r13 = n (for inner loop)
    # r14 = row pointer
    # r15 = x pointer

    # At entry: r12 = i, rbp = m, rbx = n, rdx = A, rcx = x, r9 = tmp

    # We'll jump to a clean implementation:

phase1_outer_clean:
    xorl    %r12d, %r12d        # i = 0
phase1_loop_i:
    cmpq    %rbp, %r12
    jge     phase2_start

    # Initialize accumulator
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
    jmp     phase1_loop_i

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
