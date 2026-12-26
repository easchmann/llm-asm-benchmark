    .text
    .globl bicg
    .type bicg, @function

bicg:
    # System V AMD64 ABI:
    # rdi = m
    # rsi = n
    # rdx = A (row-major n x m)
    # rcx = s (output, m elements)
    # r8  = q (output, n elements)
    # r9  = p (input, m elements)
    # [rsp+8] = r (input, n elements)

    # Save callee-saved registers: rbx, r12, r13, r14, r15
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Now:
    # [rsp]   = r15
    # [rsp+8] = r14
    # [rsp+16]= r13
    # [rsp+24]= r12
    # [rsp+32]= rbx
    # [rsp+40]= return address
    # [rsp+48]= r (the 7th argument)

    movq    48(%rsp), %r11       # r11 = r pointer

    # Save input values into callee-saved and other registers
    movq    %rdi, %r12           # r12 = m
    movq    %rsi, %r13           # r13 = n
    movq    %rdx, %rbx           # rbx = A
    movq    %rcx, %r14           # r14 = s
    movq    %r8,  %r15           # r15 = q
    # p is in r9, we'll keep it in r9 or copy to another reg
    # Let's use r10 for p
    movq    %r9, %r10            # r10 = p

    # Zero out s[0..m-1]
    xorpd   %xmm0, %xmm0
    testq   %r12, %r12
    jle     .L_zero_done

    xorq    %rax, %rax           # rax = index j
.L_zero_loop:
    cmpq    %r12, %rax
    jge     .L_zero_done
    movsd   %xmm0, 0(%r14, %rax, 8)
    incq    %rax
    jmp     .L_zero_loop
.L_zero_done:

    # Main computation:
    # For i = 0 to n-1:
    #   ri = r[i]
    #   row = A + i*m
    #   qacc = 0
    #   For j = 0 to m-1:
    #     val = row[j]
    #     s[j] += val * ri
    #     qacc += val * p[j]
    #   q[i] = qacc

    testq   %r13, %r13
    jle     .L_all_done

    xorq    %rax, %rax           # rax = i

.L_row_loop:
    cmpq    %r13, %rax
    jge     .L_all_done

    # ri = r[i]
    movsd   0(%r11, %rax, 8), %xmm0

    # row pointer = A + i*m
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    0(%rbx, %rcx), %rcx   # rcx = &A[i*m]

    # qacc = 0
    xorpd   %xmm3, %xmm3

    # Inner loop over j
    xorq    %rdi, %rdi           # rdi = j
    testq   %r12, %r12
    je      .L_row_inner_done

.L_col_loop:
    cmpq    %r12, %rdi
    jge     .L_row_inner_done

    # val = A[i*m + j]
    movsd   0(%rcx, %rdi, 8), %xmm1

    # s[j] += val * ri
    mulsd   %xmm0, %xmm1              # xmm1 = val * ri
    addsd   0(%r14, %rdi, 8), %xmm1   # xmm1 = s[j] + val*ri
    movsd   %xmm1, 0(%r14, %rdi, 8)

    # qacc += val * p[j]
    # Reload val since xmm1 was modified
    movsd   0(%rcx, %rdi, 8), %xmm1   # xmm1 = val
    mulsd   0(%r10, %rdi, 8), %xmm1   # xmm1 = val * p[j]
    addsd   %xmm1, %xmm3              # qacc += val * p[j]

    incq    %rdi
    jmp     .L_col_loop

.L_row_inner_done:
    # q[i] = qacc
    movsd   %xmm3, 0(%r15, %rax, 8)

    incq    %rax
    jmp     .L_row_loop

.L_all_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size bicg, .-bicg
