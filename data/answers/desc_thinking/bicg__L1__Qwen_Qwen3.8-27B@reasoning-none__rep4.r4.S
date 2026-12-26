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
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 5 pushes, original rsp = rsp + 40
    # Load r from stack argument
    # The r pointer is at [orig_rsp + 0] = [rsp + 40 + 8] = [rsp + 48]
    movq    48(%rsp), %r15   # r15 = r

    # Assign registers:
    # r12 = m
    # r13 = n
    # r14 = A
    # rbx = s
    # r15 = r (already loaded)
    # We'll use:
    # - %rax for loop counters
    # - %rcx, %rdx, %rsi, %rdi, %r8, %r9 as needed (caller-saved)
    # - %rbp is not used here since we don't have a frame pointer

    movq    %rdi, %r12       # r12 = m
    movq    %rsi, %r13       # r13 = n
    movq    %rdx, %r14       # r14 = A
    movq    %rcx, %rbx       # rbx = s
    # r8 = q, r9 = p, r15 = r

    # Step 1: Zero s[0..m-1]
    testq   %r12, %r12
    je      .Lzero_done
    xorl    %eax, %eax
.Lzero_loop:
    cmpq    %r12, %rax
    jge     .Lzero_done
    movq    $0, 0(%rbx,%rax,8)    # store 0.0 as double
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
    movsd   0(%r15,%rax,8), %xmm0  # xmm0 = r[i]

    # q[i] starts at 0
    xorps   %xmm1, %xmm1           # xmm1 = q[i] accumulator = 0

    # Inner loop j = 0..m-1
    xorl    %edx, %edx

.Linner:
    cmpq    %r12, %rdx
    jge     .Linner_end

    # a = row_ptr[j]
    movsd   0(%rcx,%rdx,8), %xmm2

    # q_acc += a * p[j]
    movsd   0(%r9,%rdx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    # s[j] += r_val * a
    movsd   0(%rbx,%rdx,8), %xmm4
    mulsd   %xmm0, %xmm2
    addsd   %xmm4, %xmm2
    movsd   %xmm2, 0(%rbx,%rdx,8)

    incq    %rdx
    jmp     .Linner
.Linner_end:

    # Store q[i]
    movsd   %xmm1, 0(%r8,%rax,8)

    incq    %rax
    jmp     .Louter
.Lend:

    # Epilogue
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack, "", @progbits
