    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Function prologue (not strictly needed for leaf function, but we save callee-saved regs)
    pushq   %rbp
    movq    %rsp, %rbp
    
    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)
    
    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    
    # Move n to a register we can use
    movq    %rdi, %r8
    
    # We'll process 4 doubles at a time using AVX2 (ymm registers)
    # First broadcast 'a' to all lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0
    
    # Process in blocks of 4
    xorl    %ecx, %ecx          # i = 0
    movq    %r8, %rax           # n
    shrq    $2, %rax            # n/4 (number of 4-element blocks)
    testq   %rax, %rax
    je      .Lloop_tail         # if no full blocks, go to tail
    
.Lloop_main:
    # Load 4 doubles from x and y
    vmovupd (%rsi,%rcx,8), %ymm1    # x[ecx..ecx+3]
    vmovupd (%rdx,%rcx,8), %ymm2    # y[ecx..ecx+3]
    
    # y[i..i+3] += a * x[i..i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2
    
    # Store result
    vmovupd %ymm2, (%rdx,%rcx,8)
    
    # Advance
    addq    $4, %rcx
    decq    %rax
    jnz     .Lloop_main
    
.Lloop_tail:
    # Handle remaining elements (0 to 3)
    movq    %r8, %rax
    andq    $3, %rax            # n % 4
    testq   %rax, %rax
    je      .Ldone
    
.Lloop_tail_single:
    # Load one double from x and y
    movsd   (%rsi,%rcx,8), %xmm1
    movsd   (%rdx,%rcx,8), %xmm2
    
    # y[i] += a * x[i]
    vfmadd231sd  %xmm1, %xmm0, %xmm2
    
    movsd   %xmm2, (%rdx,%rcx,8)
    
    incq    %rcx
    decq    %rax
    jnz     .Lloop_tail_single
    
.Ldone:
    # Restore callee-saved registers
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    
.size axpy, .-axpy
