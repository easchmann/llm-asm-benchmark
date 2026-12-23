    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Args (System V x86-64):
    #   rdi  = n
    #   xmm0 = alpha
    #   xmm1 = beta
    #   rsi  = A
    #   rdx  = B
    #   rcx  = tmp
    #   r8   = x
    #   r9   = y

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Save alpha and beta to callee-saved xmm registers
    movapd  %xmm0, %xmm6
    movapd  %xmm1, %xmm7

    # r12 = n
    # r13 = A
    # r14 = B
    # r15 = tmp
    # rbx = x (original pointer, will be restored each outer iteration)
    # r11 = y
    # r10 = n (for inner loop)
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8,  %rbx
    movq    %r9,  %r11

    xorl    %ecx, %ecx

.Louter:
    cmpq    %r12, %rcx
    jge     .Ldone

    # Compute byte offset for row i
    movq    %rcx, %r10
    imulq   %r12, %r10
    shlq    $3, %r10        # r10 = i * n * 8

    # Pointers to current row of A and B
    leaq    (%r13, %r10), %rsi   # rsi = &A[i*n]
    leaq    (%r14, %r10), %rdx   # rdx = &B[i*n]

    # Accumulators
    xorpd   %xmm0, %xmm0   # accA
    xorpd   %xmm1, %xmm1   # accB

    # Inner loop counter
    movq    %r12, %rcx     # reuse rcx for inner count (we saved i in %ecx before? No, we need i for next iteration)
    # Actually, let's use a different approach. Save i somewhere else.
    # Let me restructure: use r10 for n, and keep i in ecx but we need it after inner loop.
    # Better: use r12 for n, and use a separate register for inner count.

    # Let me use:
    # r12 = n (unchanged)
    # rcx = i (current outer index)
    # For inner loop, use r10 as counter
    movq    %r12, %r10     # inner count = n

    leaq    (%rbx), %rax   # rax = x pointer (current, starts at beginning each time)
    leaq    (%rsi), %r8    # r8 = A row pointer (current)
    leaq    (%rdx), %r9    # r9 = B row pointer (current) - but r9 is y! 
    # Conflict. Let me use different registers.

    # Let me redo register allocation:
    # r12 = n
    # r13 = A base
    # r14 = B base
    # r15 = tmp pointer
    # rbx = x base
    # r11 = y pointer
    # r10 = inner loop counter
    # rax = current x element pointer
    # r8  = current A row element pointer  
    # r9  = current B row element pointer -- CONFLICT with y
    # Let me use rdi for B row pointer instead (rdi was n, already saved to r12)

    movq    %r12, %r10     # inner count
    leaq    (%rbx), %rax   # rax = &x[0]
    leaq    (%rsi), %r8    # r8 = &A[i*n]
    leaq    (%rdx), %rdi   # rdi = &B[i*n]

.Linner:
    testq   %r10, %r10
    jle     .Linner_done

    # Load x[j]
    movsd   (%rax), %xmm2

    # A[i,j] * x[j]
    movsd   (%r8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0

    # B[i,j] * x[j]
    movsd   (%rdi), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1

    # Advance pointers
    addq    $8, %rax
    addq    $8, %r8
    addq    $8, %rdi
    decq    %r10
    jmp     .Linner

.Linner_done:
    # tmp[i] = accA
    movsd   %xmm0, (%r15)

    # y[i] = alpha * accA + beta * accB
    # xmm6 = alpha, xmm7 = beta
    mulsd   %xmm6, %xmm0   # alpha * accA
    mulsd   %xmm7, %xmm1   # beta * accB
    addsd   %xmm1, %xmm0   # sum
    movsd   %xmm0, (%r11)

    # Advance tmp and y pointers
    addq    $8, %r15
    addq    $8, %r11

    # Next outer iteration
    incq    %rcx
    jmp     .Louter

.Ldone:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size gesummv, . - gesummv
    .section .note.GNU-stack, "", @progbits
