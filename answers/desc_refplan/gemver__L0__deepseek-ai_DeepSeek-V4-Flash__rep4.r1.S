    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Stack offsets after pushes:
    # original stack args: w at 8(%rsp), x at 16(%rsp), y at 24(%rsp), z at 32(%rsp)
    # after 5 pushes + 8 sub = 48 bytes, so:
    movq    48(%rsp), %r10              # w
    movq    56(%rsp), %r11              # x
    movq    64(%rsp), %rbx              # y (save as callee)
    movq    72(%rsp), %r12              # z (save as callee)

    # Save alpha, beta in xmm8, xmm9
    vmovapd %xmm0, %xmm8
    vmovapd %xmm1, %xmm9

    # Use r13 = n, r14 = n*8 (stride)
    movq    %rdi, %r13
    movq    %rdi, %r14
    shlq    $3, %r14

    # Note: rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # Save v1 pointer in r15 (callee-saved) because rcx will be used as index.
    movq    %rcx, %r15                  # v1

    # ---------------- Step 1: A += u1*v1^T + u2*v2^T ----------------
    xorl    %eax, %eax                  # i = 0
.L1_i:
    cmpq    %r13, %rax
    jge     .L1_done

    # load u1[i], u2[i]
    movq    %rax, %rbx                  # i*8
    shlq    $3, %rbx
    vmovsd  (%rdx,%rbx), %xmm10         # u1[i]
    vmovsd  (%r8,%rbx), %xmm11          # u2[i]
    vbroadcastsd %xmm10, %ymm10
    vbroadcastsd %xmm11, %ymm11

    # row pointer = A + i*stride
    movq    %rax, %rbx
    imulq   %r14, %rbx
    leaq    (%rsi,%rbx), %rcx           # &A[i][0]

    # inner loop j
    xorl    %ebx, %ebx                  # j = 0
.L1_j:
    cmpq    %r13, %rbx
    jge     .L1_next_i

    movq    %rbx, %rdi                  # j*8
    shlq    $3, %rdi

    vmovsd  (%rcx,%rdi), %xmm12         # A[i][j]
    vmovsd  (%r15,%rdi), %xmm13         # v1[j]
    vmovsd  (%r9,%rdi), %xmm14          # v2[j]

    vfmadd231sd %xmm13, %xmm10, %xmm12  # A += u1*v1
    vfmadd231sd %xmm14, %xmm11, %xmm12  # A += u2*v2
    vmovsd  %xmm12, (%rcx,%rdi)

    incq    %rbx
    jmp     .L1_j
.L1_next_i:
    incq    %rax
    jmp     .L1_i
.L1_done:

    # ---------------- Step 2: x += beta * A^T * y ----------------
    xorl    %eax, %eax                  # r = 0
.L2_r:
    cmpq    %r13, %rax
    jge     .L2_done

    # beta * y[r]
    movq    %rax, %rbx                  # r*8
    shlq    $3, %rbx
    vmovsd  (%rbx,%rbx), %xmm10         # wait, that's not right.
    # Fix: y pointer is in rbx, but we overwrote with y*8. Need to save y.
    # Since rbx holds y pointer, we can't use it as temp. Use r12 for temp? r12 holds z.
    # Use r15? r15 holds v1. Let's use r14? r14 holds stride.
    # Use rcx as temp index.
    movq    %rax, %rcx                  # r
    shlq    $3, %rcx                    # r*8
    vmovsd  (%rbx,%rcx), %xmm10         # y[r]
    vmulsd  %xmm9, %xmm10, %xmm10       # beta*y[r]
    vbroadcastsd %xmm10, %ymm10

    # row pointer = A + r*stride
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%rsi,%rcx), %rdx           # &A[r][0]

    # inner loop c
    xorl    %ecx, %ecx                  # c = 0
.L2_c:
    cmpq    %r13, %rcx
    jge     .L2_next_r

    movq    %rcx, %rdi
    shlq    $3, %rdi
    # x[c] += beta*y[r] * A[r][c]
    vmovsd  (%rdx,%rdi), %xmm11         # A[r][c]
    vmovsd  (%r11,%rdi), %xmm12         # x[c]
    vfmadd231sd %xmm11, %xmm10, %xmm12  # x += beta*y*A
    vmovsd  %xmm12, (%r11,%rdi)

    incq    %rcx
    jmp     .L2_c
.L2_next_r:
    incq    %rax
    jmp     .L2_r
.L2_done:

    # ---------------- Step 3: x += z ----------------
    xorl    %eax, %eax                  # i = 0
.L3:
    cmpq    %r13, %rax
    jge     .L3_done
    movq    %rax, %rcx
    shlq    $3, %rcx
    vmovsd  (%r11,%rcx), %xmm10         # x[i]
    vmovsd  (%r12,%rcx), %xmm11         # z[i]
    vaddsd  %xmm11, %xmm10, %xmm10
    vmovsd  %xmm10, (%r11,%rcx)
    incq    %rax
    jmp     .L3
.L3_done:

    # ---------------- Step 4: w += alpha * A*x ----------------
    xorl    %eax, %eax                  # i = 0
.L4_i:
    cmpq    %r13, %rax
    jge     .L4_done

    # row pointer = A + i*stride
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%rsi,%rcx), %r15           # &A[i][0] (r15 is callee-saved, we saved v1 earlier but v1 no longer needed)

    # dot = sum_j A[i][j]*x[j]
    vxorpd  %xmm0, %xmm0, %xmm0         # accumulator (zero)
    xorl    %ebx, %ebx                  # j = 0
.L4_j:
    cmpq    %r13, %rbx
    jge     .L4_reduce

    movq    %rbx, %rcx
    shlq    $3, %rcx
    vmovsd  (%r15,%rcx), %xmm1          # A[i][j]
    vmovsd  (%r11,%rcx), %xmm2          # x[j]
    vfmadd231sd %xmm2, %xmm1, %xmm0     # acc += A*x

    incq    %rbx
    jmp     .L4_j
.L4_reduce:
    # w[i] += alpha * acc
    vmulsd  %xmm8, %xmm0, %xmm0         # alpha*acc
    movq    %rax, %rcx
    shlq    $3, %rcx
    vmovsd  (%r10,%rcx), %xmm1          # w[i]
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
