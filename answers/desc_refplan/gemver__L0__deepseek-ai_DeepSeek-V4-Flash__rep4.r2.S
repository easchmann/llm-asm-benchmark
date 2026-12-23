    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Stack layout after pushes+sub:
    # original stack args (w,x,y,z) were at 8,16,24,32(%rsp) at entry.
    # after 5 pushes (40 bytes) + 8 sub = 48 bytes offset,
    # so now:
    # w  -> 48(%rsp)
    # x  -> 56(%rsp)
    # y  -> 64(%rsp)
    # z  -> 72(%rsp)

    movq    48(%rsp), %r10   # w
    movq    56(%rsp), %r11   # x
    movq    64(%rsp), %r12   # y
    movq    72(%rsp), %r13   # z

    # Save alpha, beta in xmm8, xmm9
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Keep n in r14, stride = 8*n in r15
    movq    %rdi, %r14
    movq    %rdi, %r15
    shlq    $3, %r15        # stride = 8*n

    # Now we have:
    # rdi = n, rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
    # r10 = w, r11 = x, r12 = y, r13 = z
    # r14 = n, r15 = stride

    # Save v1 pointer in rbx (will be used only in step 1)
    movq    %rcx, %rbx

    # ---------- Step 1: A += u1*v1^T + u2*v2^T ----------
    xorl    %eax, %eax          # i = 0
.L1_i:
    cmpq    %r14, %rax
    jge     .L1_done

    # load u1[i] and u2[i]
    movq    %rax, %rcx
    shlq    $3, %rcx
    vmovsd  (%rdx,%rcx), %xmm10
    vmovsd  (%r8,%rcx), %xmm11
    vbroadcastsd %xmm10, %ymm10
    vbroadcastsd %xmm11, %ymm11

    # row pointer = A + i*stride
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%rsi,%rcx), %rcx   # &A[i][0], use rcx as row ptr

    # inner loop j
    xorl    %edx, %edx          # j = 0
.L1_j:
    cmpq    %r14, %rdx
    jge     .L1_next_i

    movq    %rdx, %rdi
    shlq    $3, %rdi

    vmovsd  (%rcx,%rdi), %xmm12       # A[i][j]
    vmovsd  (%rbx,%rdi), %xmm13       # v1[j]
    vmovsd  (%r9,%rdi), %xmm14        # v2[j]

    vfmadd231sd %xmm13, %xmm10, %xmm12
    vfmadd231sd %xmm14, %xmm11, %xmm12
    vmovsd  %xmm12, (%rcx,%rdi)

    incq    %rdx
    jmp     .L1_j
.L1_next_i:
    incq    %rax
    jmp     .L1_i
.L1_done:

    # ---------- Step 2: x += beta * A^T * y ----------
    # r10 = w, r11 = x, r12 = y, r13 = z
    xorl    %eax, %eax          # r = 0
.L2_r:
    cmpq    %r14, %rax
    jge     .L2_done

    # beta*y[r]
    movq    %rax, %rcx
    shlq    $3, %rcx
    vmovsd  (%r12,%rcx), %xmm10
    vmulsd  %xmm9, %xmm10, %xmm10
    vbroadcastsd %xmm10, %ymm10

    # row pointer = A + r*stride
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%rsi,%rcx), %rcx   # &A[r][0]

    # inner loop c
    xorl    %edx, %edx          # c = 0
.L2_c:
    cmpq    %r14, %rdx
    jge     .L2_next_r

    movq    %rdx, %rdi
    shlq    $3, %rdi
    vmovsd  (%rcx,%rdi), %xmm11       # A[r][c]
    vmovsd  (%r11,%rdi), %xmm12       # x[c]
    vfmadd231sd %xmm11, %xmm10, %xmm12
    vmovsd  %xmm12, (%r11,%rdi)

    incq    %rdx
    jmp     .L2_c
.L2_next_r:
    incq    %rax
    jmp     .L2_r
.L2_done:

    # ---------- Step 3: x += z ----------
    xorl    %eax, %eax
.L3:
    cmpq    %r14, %rax
    jge     .L3_done
    movq    %rax, %rcx
    shlq    $3, %rcx
    vmovsd  (%r11,%rcx), %xmm10
    vmovsd  (%r13,%rcx), %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r11,%rcx)
    incq    %rax
    jmp     .L3
.L3_done:

    # ---------- Step 4: w += alpha * A*x ----------
    xorl    %eax, %eax          # i = 0
.L4_i:
    cmpq    %r14, %rax
    jge     .L4_done

    # row pointer = A + i*stride
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%rsi,%rcx), %rcx   # &A[i][0]

    # dot = sum_j A[i][j]*x[j]
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx          # j = 0
.L4_j:
    cmpq    %r14, %rdx
    jge     .L4_reduce

    movq    %rdx, %rdi
    shlq    $3, %rdi
    vmovsd  (%rcx,%rdi), %xmm1
    vmovsd  (%r11,%rdi), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0

    incq    %rdx
    jmp     .L4_j
.L4_reduce:
    vmulsd  %xmm8, %xmm0, %xmm0
    movq    %rax, %rcx
    shlq    $3, %rcx
    vmovsd  (%r10,%rcx), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rcx)

    incq    %rax
    jmp     .L4_i
.L4_done:

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
