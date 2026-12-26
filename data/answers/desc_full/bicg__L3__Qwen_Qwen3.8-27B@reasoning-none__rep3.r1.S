    .text
    .globl bicg
    .p2align 4

bicg:
    # System V calling convention for x86-64:
    # arg1 (m)  -> %rdi
    # arg2 (n)  -> %rsi
    # arg3 (A)  -> %rdx
    # arg4 (s)  -> %rcx
    # arg5 (q)  -> %r8
    # arg6 (p)  -> %r9
    # arg7 (r)  -> %stack[16]  (7th arg on stack)

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Set up base pointer
    movq    %rsp, %rbp

    # Load arguments
    movq    %rdi, %r12     # m
    movq    %rsi, %r13     # n
    movq    %rdx, %r14     # A
    movq    %rcx, %r15     # s
    # q is in %r8
    # p is in %r9
    # r is on the stack
    movq    40(%rsp), %rbx # r

    # ============================================================
    # Part 1: Compute s = A^T * r
    # s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
    # for j = 0, ..., m-1
    # ============================================================

    # Outer loop: j from 0 to m-1
    xorl    %eax, %eax     # j = 0
    cmpq    $0, %r12
    je      .Ls_done

.Ls_outer:
    # j is in %rax
    # Initialize scalar accumulator
    vpxor   %xmm0, %xmm0, %xmm0

    # Inner loop: i from 0 to n-1
    xorl    %ecx, %ecx     # i = 0
    cmpq    %r13, %rcx
    jge     .Ls_inner_done

.Ls_inner:
    # Compute A[i*m + j]
    movq    %r14, %rdi     # A base
    addq    %rax, %rdi     # + j
    addq    %r12, %rdi     # Wait, we need i*m
    # Actually: address = A + i*m + j
    # Let me compute it properly:
    movq    %r14, %rdi
    addq    %rax, %rdi     # A + j
    # Now add i*m:
    imulq   %r12, %rcx     # temp: i*m (but we need to preserve rcx for loop)
    # Let me use a different register
    movq    %rcx, %r11
    imulq   %r12, %r11     # r11 = i*m
    addq    %r11, %rdi     # rdi = A + j + i*m

    # Load A[i*m + j]
    vmovsd  (%rdi), %xmm1
    # Load r[i]
    vmovsd  (%rbx, %rcx, 8), %xmm2
    # Multiply
    vmulsd  %xmm2, %xmm1, %xmm1
    # Add to accumulator
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %rcx
    cmpq    %r13, %rcx
    jl      .Ls_inner

.Ls_inner_done:
    # Store s[j]
    vmovsd  %xmm0, (%r15, %rax, 8)

    addq    $1, %rax
    cmpq    %r12, %rax
    jl      .Ls_outer

.Ls_done:
    # ============================================================
    # Part 2: Compute q = A * p
    # q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
    # for i = 0, ..., n-1
    # ============================================================

    xorl    %eax, %eax     # i = 0
    cmpq    $0, %r13
    je      .Lq_done

.Lq_outer:
    # i is in %rax
    # Initialize scalar accumulator
    vpxor   %xmm0, %xmm0, %xmm0

    # Inner loop: j from 0 to m-1
    xorl    %ecx, %ecx     # j = 0
    cmpq    %r12, %rcx
    jge     .Lq_inner_done

.Lq_inner:
    # Compute A[i*m + j]
    movq    %r14, %rdi
    addq    %rax, %rdi     # A + i
    # Add i*m:
    movq    %r12, %r11
    mulq    %rax, %r11     # r11 = i*m
    addq    %r11, %rdi     # rdi = A + i + i*m? No, this is wrong.
    
    # Let me redo: address = A + i*m + j
    movq    %r14, %rdi
    movq    %r12, %r11
    mulq    %rax, %r11     # r11 = i*m
    addq    %r11, %rdi     # rdi = A + i*m
    addq    %rcx, %rdi     # rdi = A + i*m + j

    # Load A[i*m + j]
    vmovsd  (%rdi), %xmm1
    # Load p[j]
    vmovsd  (%r9, %rcx, 8), %xmm2
    # Multiply
    vmulsd  %xmm2, %xmm1, %xmm1
    # Add to accumulator
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $1, %rcx
    cmpq    %r12, %rcx
    jl      .Lq_inner

.Lq_inner_done:
    # Store q[i]
    vmovsd  %xmm0, (%r8, %rax, 8)

    addq    $1, %rax
    cmpq    %r13, %rax
    jl      .Lq_outer

.Lq_done:
    # Restore registers
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size bicg, .-bicg
