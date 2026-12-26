.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    movq    %rsp, %rbp
    subq    $16, %rsp

    # Arguments per System V ABI:
    # rdi = n (long)
    # xmm0 = alpha
    # xmm1 = beta
    # rdx = A
    # rcx = u1
    # r8 = v1
    # r9 = u2
    # [rsp+16+8*8] = v2 (stack)
    # [rsp+16+9*8] = w
    # [rsp+16+10*8] = x
    # [rsp+16+11*8] = y
    # [rsp+16+12*8] = z

    movq    %rdi, %r12       # n
    movsd   %xmm0, -8(%rbp)  # alpha
    movsd   %xmm1, -16(%rbp) # beta
    movq    %rdx, %r13       # A
    movq    %rcx, %r14       # u1
    movq    %r8, %r15        # v1
    movq    %r9, %rbx        # u2
    movq    56(%rbp), %r11   # v2
    movq    64(%rbp), %r14   # wait, r14 was u1, need different
    # Let me redo register assignment
    # Actually, let me use stack for all pointers to be safe
    addq    $16, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

# Actually, let me rewrite this properly.

gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    movq    %rsp, %rbp
    subq    $32, %rsp

    # Save arguments
    movq    %rdi, -8(%rbp)       # n
    movsd   %xmm0, -16(%rbp)     # alpha
    movsd   %xmm1, -24(%rbp)     # beta
    movq    %rdx, -32(%rbp)      # A
    movq    %rcx, -40(%rbp)      # u1
    movq    %r8, -48(%rbp)       # v1
    movq    %r9, -56(%rbp)       # u2
    movq    16(%rbp), -64(%rbp)  # v2 (from stack, 8th arg is at rsp+8+8=16 after push rbp? Let me think)
    # Actually with System V: first 6 args in registers, rest on stack
    # Args: 1:n(rdi), 2:alpha(xmm0), 3:beta(xmm1), 4:A(rdx), 5:u1(rcx), 6:v1(r8), 7:u2(r9), 8:v2(stack), 9:w(stack), 10:x(stack), 11:y(stack), 12:z(stack)
    # After push rbp, rsp points to return address + old rbp
    # So v2 is at 16(%rbp), w at 24(%rbp), x at 32(%rbp), y at 40(%rbp), z at 48(%rbp)
    movq    24(%rbp), -72(%rbp)  # w
    movq    32(%rbp), -80(%rbp)  # x
    movq    40(%rbp), -88(%rbp)  # y
    movq    48(%rbp), -96(%rbp)  # z

    # Load n into r12 for comparison
    movq    -8(%rbp), %r12

    # If n == 0, just return
    testq   %r12, %r12
    je      .L_end

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # for i in 0..n-1
    #   for j in 0..n-1
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

    # Use r14 = i, r15 = j
    # Load pointers
    movq    -32(%rbp), %rbx     # A
    movq    -40(%rbp), %r13     # u1
    movq    -48(%rbp), %r14     # v1
    movq    -56(%rbp), %r11     # u2
    movq    -64(%rbp), %r15     # v2

    xorl    %eax, %eax          # i = 0
.L_p1_i:
    cmpq    %r12, %rax
    jge     .L_p1_done

    # Load u1[i] and u2[i]
    movsd   (%r13,%rax,8), %xmm0
    movsd   (%r11,%rax,8), %xmm1

    # Pointer to row i of A
    leaq    (%rbx,%rax,8), %r14  # this is wrong, need rax*n
    # Actually A[i*n + j], so base = A + i*n*8
    # Let's use: row_ptr = A + i*n*8
    # i*n in eax? n is r12, i is rax
    # Multiply i*n
    movq    %rax, %rcx
    mulq    %r12
    salq    $3, %rcx              # *8
    leaq    (%rbx,%rcx), %r14     # row pointer

    xorl    %ecx, %ecx            # j = 0
.L_p1_j:
    cmpq    %r12, %rcx
    jge     .L_p1_i_done

    # Load v1[j] and v2[j]
    movsd   (%r15,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm2          # u1[i]*v1[j]
    movsd   8(%rbp,%rcx,8), %xmm3  # wait, v2 is at r15? No, r15 is v1
    # I mixed up registers. Let me reassign:
    # r13 = u1, r14 = v1, r11 = u2, r15 = v2, rbx = A
    # So v2 is in r15
    movsd   (%r15,%rcx,8), %xmm3
    mulsd   %xmm1, %xmm3          # u2[i]*v2[j]
    addsd   %xmm3, %xmm2          # sum

    # Add to A[i*n+j]
    movsd   (%r14,%rcx,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r14,%rcx,8)

    incq    %rcx
    jmp     .L_p1_j
.L_p1_i_done:
    incq    %rax
    jmp     .L_p1_i
.L_p1_done:

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    # for i in 0..n-1
    #   sum = 0
    #   for j in 0..n-1
    #     sum += A[j*n+i] * y[j]
    #   x[i] += beta * sum

    movq    -72(%rbp), %rbx     # w (not needed here but let's keep)
    movq    -32(%rbp), %r13     # A
    movq    -88(%rbp), %r14     # y
    movq    -80(%rbp), %r15     # x
    movsd   -24(%rbp), %xmm0    # beta

    xorl    %eax, %eax          # i = 0
.L_p2_i:
    cmpq    %r12, %rax
    jge     .L_p2_done

    # Compute sum for column i
    xorpd   %xmm1, %xmm1        # sum = 0 (scalar)
    xorl    %ecx, %ecx          # j = 0
.L_p2_j:
    cmpq    %r12, %rcx
    jge     .L_p2_add

    # A[j*n + i]
    movq    %rcx, %r11
    mulq    %r12
    salq    $3, %r11
    leaq    (%r13,%r11), %r11   # base for row j
    # A[j*n+i] is at r11 + i*8
    movsd   (%r11,%rax,8), %xmm2
    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    incq    %rcx
    jmp     .L_p2_j
.L_p2_add:
    # x[i] += beta * sum
    mulsd   %xmm0, %xmm1
    movsd   (%r15,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r15,%rax,8)

    incq    %rax
    jmp     .L_p2_i
.L_p2_done:

    # Phase 3: x[i] += z[i]
    movq    -96(%rbp), %rbx     # z
    movq    -80(%rbp), %r13     # x
    xorl    %eax, %eax          # i = 0
.L_p3:
    cmpq    %r12, %rax
    jge     .L_p3_done
    movsd   (%r13,%rax,8), %xmm0
    movsd   (%rbx,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r13,%rax,8)
    incq    %rax
    jmp     .L_p3
.L_p3_done:

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    # for i in 0..n-1
    #   sum = 0
    #   for j in 0..n-1
    #     sum += A[i*n+j] * x[j]
    #   w[i] += alpha * sum

    movq    -32(%rbp), %r13     # A
    movq    -80(%rbp), %r14     # x
    movq    -72(%rbp), %r15     # w
    movsd   -16(%rbp), %xmm0    # alpha

    xorl    %eax, %eax          # i = 0
.L_p4_i:
    cmpq    %r12, %rax
    jge     .L_end

    # Compute sum for row i
    xorpd   %xmm1, %xmm1        # sum = 0
    # Row pointer for A[i*n]
    movq    %rax, %rcx
    mulq    %r12
    salq    $3, %rcx
    leaq    (%r13,%rcx), %r11   # row pointer

    xorl    %ecx, %ecx          # j = 0
.L_p4_j:
    cmpq    %r12, %rcx
    jge     .L_p4_add

    movsd   (%r11,%rcx,8), %xmm2
    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm1

    incq    %rcx
    jmp     .L_p4_j
.L_p4_add:
    # w[i] += alpha * sum
    mulsd   %xmm0, %xmm1
    movsd   (%r15,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r15,%rax,8)

    incq    %rax
    jmp     .L_p4_i
.L_end:
    addq    $32, %rsp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
