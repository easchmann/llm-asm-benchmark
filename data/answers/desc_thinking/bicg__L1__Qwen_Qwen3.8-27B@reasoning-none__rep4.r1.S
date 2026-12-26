    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Arguments (System V):
    # %rdi = m
    # %rsi = n
    # %rdx = A
    # %rcx = s
    # %r8  = q
    # %r9  = p
    # [orig_rsp+0] = r

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes, original rsp = rsp + 48
    # Load r from stack argument
    movq    48(%rsp), %r15   # r15 = r
    # But we need s too. Let me reassign:
    # r12 = m
    # r13 = n
    # r14 = A
    # rbx = s
    # rbp = q
    # r11 = p (caller-saved, no calls so ok)
    # r10 = r
    # We'll use r15 for something else or keep it.

    movq    %rdi, %r12       # r12 = m
    movq    %rsi, %r13       # r13 = n
    movq    %rdx, %r14       # r14 = A
    movq    %rcx, %rbx       # rbx = s
    movq    %r8,  %rbp       # rbp = q
    movq    %r9,  %r11       # r11 = p
    # r10 = r, load from stack
    movq    48(%rsp), %r10   # r10 = r

    # Step 1: Zero s[0..m-1]
    testq   %r12, %r12
    je      .Lzero_done
    xorl    %eax, %eax
.Lzero_loop:
    cmpq    %r12, %rax
    jge     .Lzero_done
    movq    $0, 0(%rbx,%rax,8)
    incq    %rax
    jmp     .Lzero_loop
.Lzero_done:

    # Step 2: Outer loop i = 0..n-1
    testq   %r13, %r13
    je      .Lend
    xorl    %eax, %eax

.Louter:
    cmpq    %r13, %rax
    jge     .Lend

    # row_ptr = A + i*m*8
    movq    %r12, %rcx
    imulq   %rax, %rcx
    leaq    (%r14,%rcx,8), %rcx   # rcx = row pointer

    # r_val = r[i]
    movsd   0(%r10,%rax,8), %xmm0  # xmm0 = r[i]

    # q[i] starts at 0
    xorps   %xmm1, %xmm1           # xmm1 = q[i] accumulator = 0

    # Inner loop j = 0..m-1
    xorl    %r8d, %r8d

.Linner:
    cmpq    %r12, %r8
    jge     .Linner_end

    # a = row_ptr[j]
    movsd   0(%rcx,%r8,8), %xmm2

    # q_acc += a * p[j]
    movsd   0(%r11,%r8,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    # s[j] += r_val * a
    movsd   0(%rbx,%r8,8), %xmm4
    mulsd   %xmm0, %xmm2
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 0(%rbx,%r8,8)

    incq    %r8
    jmp     .Linner
.Linner_end:

    # Store q[i]
    movsd   %xmm1, 0(%rbp,%rax,8)

    incq    %rax
    jmp     .Louter
.Lend:

    # Epilogue
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack, "", @progbits
