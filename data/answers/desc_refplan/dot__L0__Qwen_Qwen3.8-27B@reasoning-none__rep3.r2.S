    .text
    .globl dot
    .type dot, @function

dot:
    # System V: rdi = n, rsi = x, rdx = y
    # Return: xmm0

    movq    %rsi, %r8           # r8 = x
    movq    %rdx, %r9           # r9 = y
    movq    %rdi, %r10          # r10 = n

    # Compute scalar_start = n & -4
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = n & -4

    # Number of vector groups (each group = 4 doubles)
    movq    %r11, %rax
    shrq    $2, %rax            # rax = number of 4-element groups

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop
    testq   %rax, %rax
    jle     .Lscalar_only

    movq    %r8, %r12           # r12 = x pointer (callee-saved, so we need to save/restore or use different regs)
    movq    %r9, %r13           # r13 = y pointer

    # Actually, we should avoid using callee-saved registers or save them.
    # Let me use only caller-saved registers for pointers.

    .Lscalar_only:
    # We'll restructure to use only caller-saved registers

.Lentry:
    # Use r8, r9 for x, y; r10 for n
    # Use rax for loop counter
    # r11, r12, r13 are callee-saved, so we must save/restore or avoid them

    # Let me redo with proper register usage
    # Save r12 and r13 if we use them, or better: use r8, r9, r10, r11 (all caller-saved? No, r11-r15 are callee-saved)
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
    # Wait, no: in System V AMD64:
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11

    # So I can use r8, r9, r10, r11 freely (caller-saved)
    # r12, r13 are callee-saved, so I must save/restore them or not use them

    # Let me restart cleanly

dot_start:
    # rdi = n, rsi = x, rdx = y
    movq    %rsi, %r8           # r8 = x (caller-saved, OK)
    movq    %rdx, %r9           # r9 = y (caller-saved, OK)
    movq    %rdi, %r10          # r10 = n (caller-saved, OK)

    # Compute n & -4
    movq    %r10, %r11
    andq    $-4, %r11           # r11 = n & -4 (caller-saved, OK)

    # Number of vector groups
    movq    %r11, %rax
    shrq    $2, %rax            # rax = number of 4-element groups

    # Clear vector accumulator
    vpxor   %ymm0, %ymm0, %ymm0

    # Vector loop using r8, r9, r11 for pointers
    testq   %rax, %rax
    jle     .Lscalar_only

    movq    %r8, %rcx           # rcx = x pointer (caller-saved)
    movq    %r9, %rdi           # rdi = y pointer (caller-saved) -- wait, rdi is the first arg register, but we can reuse it

    # Actually, let's use rcx for x ptr and rdx for y ptr (both caller-saved)
    # But rdx was the input y, we already copied it to r9
    movq    %r9, %rdx           # rdx = y pointer

    .Lvec_loop:
        vmovupd (%rcx), %ymm1
        vmovupd (%rdx), %ymm2
        vmulpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm1, %ymm0, %ymm0
        addq    $32, %rcx
        addq    $32, %rdx
        decq    %rax
        jne     .Lvec_loop

    # Reduce ymm0 to scalar in xmm0
    vextracti128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    vshufpd   $1, %xmm0, %xmm0, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0

.Lscalar_only:
    # Scalar tail from index r11 to n-1
    cmpq    %r10, %r11
    je      .Ldone

    # Use rcx for x scalar pointer, rdx for y scalar pointer
    leaq    0(%r8, %r11, 8), %rcx
    leaq    0(%r9, %r11, 8), %rdx

    .Lscalar_loop:
        vmovsd  (%rcx), %xmm1
        vmulsd  (%rdx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rcx
        addq    $8, %rdx
        addq    $1, %r11
        cmpq    %r10, %r11
        jne     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size dot, .-dot
