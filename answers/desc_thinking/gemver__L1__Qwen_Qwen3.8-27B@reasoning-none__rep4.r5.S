    .globl gemver
    .text
    .p2align 4
    .type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    movq    %rsp, %rbp

    # Parameters on entry:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8 = u2
    # r9 = v2
    # stack: [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z  (on entry, before any pushes)
    # But we've already pushed, so let's use rbp to access the original stack.
    # After pushing 8 regs + rbp = 72 bytes from original rsp.
    # rbp now points to saved rbp, which is at original_rsp - 72.
    # Original stack args were at original_rsp + 8, 16, 24, 32.
    # So in terms of rbp: rbp + 72 + 8 = rbp + 80? No.
    # rbp = original_rsp - 72
    # original_rsp + 8 = rbp + 80
    # original_rsp + 16 = rbp + 88
    # original_rsp + 24 = rbp + 96
    # original_rsp + 32 = rbp + 104

    subq    $32, %rsp

    # Load all parameters into registers
    movq    %rdi, %rbx        # rbx = n
    movq    %rsi, %r12        # r12 = A
    movq    %rdx, %r13        # r13 = u1
    movq    %rcx, %r14        # r14 = v1
    movq    %r8, %r15         # r15 = u2
    movq    %r9, %r10         # r10 = v2

    # Stack args
    movq    80(%rbp), %r11    # r11 = w
    movq    88(%rbp), %rax    # rax = x  (will overwrite, use a temp)
    # Let me use dedicated registers
    movq    88(%rbp), %r9     # r9 = x
    movq    96(%rbp), %r8     # r8 = y
    movq    104(%rbp), %rcx   # rcx = z

    # Save alpha and beta in local variables on stack
    movsd   %xmm0, -8(%rbp)   # alpha
    movsd   %xmm1, -16(%rbp)  # beta

    # rbx = n, r12 = A, r13 = u1, r14 = v1, r15 = u2, r10 = v2
    # r11 = w, r9 = x, r8 = y, rcx = z

    testq   %rbx, %rbx
    je      .L_done

    # Phase 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %eax, %eax        # i = 0
.L_p1_i:
    cmpq    %rbx, %rax
    jge     .L_p1_done

    # Compute base of row i of A: A + i*n*8
    movq    %rbx, %rdx
    imulq   %rax, %rdx, %rdx  # rdx = i * n
    leaq    (%r12,%rdx,8), %rdx  # rdx = &A[i* n] wait, rdx = i*n, then *8

    # Let me redo: offset = i * n * 8
    movq    %rbx, %rdx
    imulq   %rax, %rdx        # rdx = i * n
    leaq    (%r12,%rdx,8), %rdx  # rdx = A + (i*n)*8

    # Load u1[i] and u2[i]
    movsd   (%r13,%rax,8), %xmm0   # xmm0 = u1[i]
    movsd   (%r15,%rax,8), %xmm1   # xmm1 = u2[i]

    # Inner loop over j
    xorl    %ecx, %ecx        # j = 0
.L_p1_j:
    cmpq    %rbx, %rcx
    jge     .L_p1_j_done

    # Load v1[j] and v2[j]
    movsd   (%r14,%rcx,8), %xmm2   # xmm2 = v1[j]
    movsd   (%r10,%rcx,8), %xmm3   # xmm3 = v2[j]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm2, %xmm0         # xmm0 = u1[i] * v1[j]
    mulsd   %xmm3, %xmm1         # xmm1 = u2[i] * v2[j]
    addsd   %xmm1, %xmm0         # xmm0 = sum

    # A[i*n+j] += xmm0
    leaq    (%rdx,%rcx,8), %r11  # r11 = &A[i*n + j]
    movsd   (%r11), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%r11)

    incq    %rcx
    jmp     .L_p1_j
.L_p1_j_done:
    incq    %rax
    jmp     .L_p1_i
.L_p1_done:

    # Phase 2: x[i] += beta * sum_j A[j][i] * y[j]
    movsd   -16(%rbp), %xmm0     # xmm0 = beta
    xorl    %eax, %eax            # i = 0
.L_p2_i:
    cmpq    %rbx, %rax
    jge     .L_p2_done

    # sum = 0
    xorpd   %xmm1, %xmm1

    xorl    %ecx, %ecx            # j = 0
.L_p2_j:
    cmpq    %rbx, %rcx
    jge     .L_p2_j_done

    # A[j*n + i]
    movq    %rbx, %rdx
    imulq   %rcx, %rdx            # rdx = j * n
    addq    %rax, %rdx            # rdx = j*n + i
    movsd   (%r12,%rdx,8), %xmm2  # xmm2 = A[j][i]

    # y[j]
    movsd   (%r8,%rcx,8), %xmm3   # xmm3 = y[j]

    mulsd   %xmm3, %xmm2          # xmm2 = A[j][i] * y[j]
    addsd   %xmm2, %xmm1          # accumulate

    incq    %rcx
    jmp     .L_p2_j
.L_p2_j_done:

    # Multiply by beta
    mulsd   %xmm0, %xmm1          # xmm1 = beta * sum

    # x[i] += xmm1
    movsd   (%r9,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r9,%rax,8)

    incq    %rax
    jmp     .L_p2_i
.L_p2_done:

    # Phase 3: x[i] += z[i]
    xorl    %eax, %eax
.L_p3_i:
    cmpq    %rbx, %rax
    jge     .L_p3_done

    movsd   (%rcx,%rax,8), %xmm0  # xmm0 = z[i]
    movsd   (%r9,%rax,8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9,%rax,8)

    incq    %rax
    jmp     .L_p3_i
.L_p3_done:

    # Phase 4: w[i] += alpha * sum_j A[i][j] * x[j]
    movsd   -8(%rbp), %xmm0       # xmm0 = alpha
    xorl    %eax, %eax            # i = 0
.L_p4_i:
    cmpq    %rbx, %rax
    jge     .L_p4_done

    # sum = 0
    xorpd   %xmm1, %xmm1

    # Base of row i of A
    movq    %rbx, %rdx
    imulq   %rax, %rdx            # rdx = i * n
    leaq    (%r12,%rdx,8), %rdx  # rdx = &A[i*n]

    xorl    %ecx, %ecx            # j = 0
.L_p4_j:
    cmpq    %rbx, %rcx
    jge     .L_p4_j_done

    movsd   (%rdx,%rcx,8), %xmm2  # xmm2 = A[i][j]
    movsd   (%r9,%rcx,8), %xmm3   # xmm3 = x[j]

    mulsd   %xmm3, %xmm2          # xmm2 = A[i][j] * x[j]
    addsd   %xmm2, %xmm1          # accumulate

    incq    %rcx
    jmp     .L_p4_j
.L_p4_j_done:

    # Multiply by alpha
    mulsd   %xmm0, %xmm1          # xmm1 = alpha * sum

    # w[i] += xmm1
    movsd   (%r11,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r11,%rax,8)

    incq    %rax
    jmp     .L_p4_i
.L_p4_done:

.L_done:
    addq    $32, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
