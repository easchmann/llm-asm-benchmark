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

    # Register allocation:
    # r12 = n
    # r13 = A base
    # r14 = B base
    # r15 = tmp pointer (advancing)
    # rbx = x base
    # r11 = y pointer (advancing) - but r11 is not callee-saved, so we don't need to save/restore
    # Actually, let's use rdi for y since rdi is caller-saved and we've already stored n in r12
    # Let me use:
    # r12 = n
    # r13 = A base
    # r14 = B base
    # r15 = tmp base, will advance
    # rbx = x base
    # rsi = A row current pointer (will be recomputed each outer iteration)
    # rdx = B row current pointer (will be recomputed each outer iteration)
    # rcx = outer loop index i
    # r8  = y pointer (will advance)
    # r9  = x current pointer in inner loop
    # rdi = n (saved), also used for inner loop counter? No, let's use a different reg
    # Let me use:
    # r10 = inner loop counter
    # r11 = B row current pointer
    # rax = x current pointer in inner loop

    movq    %rdi, %r12     # n
    movq    %rsi, %r13     # A
    movq    %rdx, %r14     # B
    movq    %rcx, %r15     # tmp
    movq    %r8,  %rbx     # x
    movq    %r9,  %r8      # y (r8 will hold y pointer, advancing)

    xorl    %ecx, %ecx     # i = 0

.Louter:
    cmpq    %r12, %rcx
    jge     .Ldone

    # Compute byte offset for row i: i * n * 8
    movq    %rcx, %rax
    imulq   %r12, %rax
    shlq    $3, %rax        # rax = i * n * 8

    # Pointers to current row of A and B
    leaq    (%r13, %rax), %rsi   # rsi = &A[i*n]
    leaq    (%r14, %rax), %r11   # r11 = &B[i*n]

    # Accumulators
    xorpd   %xmm0, %xmm0   # accA
    xorpd   %xmm1, %xmm1   # accB

    # Inner loop: compute dot product of A[i,*] with x, and B[i,*] with x
    movq    %r12, %r10     # inner count = n
    leaq    (%rbx), %rax   # rax = &x[0] (start of x for this inner loop)

.Linner:
    testq   %r10, %r10
    jle     .Linner_done

    # Load x[j]
    movsd   (%rax), %xmm2

    # A[i,j] * x[j]
    movsd   (%rsi), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0

    # B[i,j] * x[j]
    movsd   (%r11), %xmm4
    mulsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm1

    # Advance pointers
    addq    $8, %rax
    addq    $8, %rsi
    addq    $8, %r11
    decq    %r10
    jmp     .Linner

.Linner_done:
    # tmp[i] = accA (store intermediate, though we compute y directly)
    movsd   %xmm0, (%r15)

    # y[i] = alpha * accA + beta * accB
    # xmm6 = alpha, xmm7 = beta
    mulsd   %xmm6, %xmm0   # alpha * accA
    mulsd   %xmm7, %xmm1   # beta * accB
    addsd   %xmm1, %xmm0   # sum
    movsd   %xmm0, (%r8)

    # Advance tmp and y pointers
    addq    $8, %r15
    addq    $8, %r8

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
