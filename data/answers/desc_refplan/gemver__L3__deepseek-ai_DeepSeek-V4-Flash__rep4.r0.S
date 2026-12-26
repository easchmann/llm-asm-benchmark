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

    movq    48(%rsp), %r10         # w
    movq    56(%rsp), %r11         # x
    movq    64(%rsp), %rbx         # y
    movq    72(%rsp), %r12         # z

    vmovapd  %xmm0, %xmm8          # alpha
    vmovapd  %xmm1, %xmm9          # beta

    # Save v1, v2 in callee-saved
    movq    %rcx, %r13             # v1
    movq    %r8, %r14              # v2

    # n & -4 for vector limit
    movl    %edi, %r15d
    andl    $-4, %r15d

    # stride in bytes per row = 8*n
    leaq    (%rdi,%rdi,8), %rax    # 9n
    subq    %rdi, %rax             # 8n
    shlq    $3, %rax               # 64n

    # 1. Update A
    xorl    %ecx, %ecx             # i = 0
.L1_row:
    cmpq    %rcx, %rdi
    jle     .L1_end

    # load u1[i], u2[i]
    vmovsd  (%rdx,%rcx,8), %xmm0
    vmovsd  (%r14,%rcx,8), %xmm1   # u2 is in r8 -> we moved to r14

    vbroadcastsd %xmm0, %ymm2
    vbroadcastsd %xmm1, %ymm3

    # base = A + i*n
    movq    %rsi, %rax
    imulq   %rdi, %rcx             # i*n (temporary)
    addq    %rcx, %rax
    movq    %rcx, %r9              # save i*n in r9 (scratch)

    xorl    %r8d, %r8d             # j = 0
.L1_col:
    cmpl    %r15d, %r8d
    jge     .L1_tail
    # vector
    vmovupd (%rax,%r8,8), %ymm4    # A
    vmovupd (%r13,%r8,8), %ymm5    # v1
    vmovupd (%r14,%r8,8), %ymm6    # v2
    vmulpd  %ymm2, %ymm5, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm6, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r8,8)
    addl    $4, %r8d
    jmp     .L1_col
.L1_tail:
    cmpq    %r8, %rdi
    jle     .L1_next
    vmovsd  (%rax,%r8,8), %xmm4
    vmovsd  (%r13,%r8,8), %xmm5
    vmovsd  (%r14,%r8,8), %xmm6
    vfmadd132sd %xmm2, %xmm4, %xmm5
    vfmadd132sd %xmm3, %xmm5, %xmm6
    vmovsd  %xmm6, (%rax,%r8,8)
    incq    %r8
    jmp     .L1_tail
.L1_next:
    movq    %r9, %rcx              # i*n back to i (since i*n == i for stride = n? No, i*n is not i)
    # Actually we need i as loop counter. We destroyed it. Use r9 as temporary i.
    addq    $1, %r9                # i++
    movq    %r9, %rcx
    jmp     .L1_row
.L1_end:

    # At this point rcx = n, but we need i for later. We'll use r9 as row counter from now on.

    # 2. x += beta * A^T y
    xorl    %ecx, %ecx             # row r = 0
.L2_row:
    cmpq    %rcx, %rdi
    jle     .L2_end
    # t = beta * y[r]
    vmovsd  (%rbx,%rcx,8), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vbroadcastsd %xmm0, %ymm2

    # col loop over j (0..n-1)
    xorl    %r8d, %r8d
.L2_col:
    cmpl    %r15d, %r8d
    jge     .L2_tail
    # load A[r][j..j+3]
    movq    %rsi, %rax
    imulq   %rdi, %rcx             # r*n
    addq    %rcx, %rax
    vmovupd (%rax,%r8,8), %ymm3
    # x[j..j+3]
    vmovupd (%r11,%r8,8), %ymm4
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%r11,%r8,8)
    addl    $4, %r8d
    jmp     .L2_col
.L2_tail:
    cmpq    %r8, %rdi
    jle     .L2_next
    movq    %rsi, %rax
    imulq   %rdi, %rcx
    addq    %rcx, %rax
    vmovsd  (%rax,%r8,8), %xmm3
    vmovsd  (%r11,%r8,8), %xmm4
    vfmadd132sd %xmm2, %xmm4, %xmm3
    vmovsd  %xmm3, (%r11,%r8,8)
    incq    %r8
    jmp     .L2_tail
.L2_next:
    incq    %rcx
    jmp     .L2_row
.L2_end:

    # 3. x += z
    xorl    %ecx, %ecx
.L3_loop:
    cmpq    %rcx, %rdi
    jle     .L3_end
    cmpl    %r15d, %ecx
    jge     .L3_tail
    vmovupd (%r11,%rcx,8), %ymm0
    vmovupd (%r12,%rcx,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx,8)
    addl    $4, %ecx
    jmp     .L3_loop
.L3_tail:
    vmovsd  (%r11,%rcx,8), %xmm0
    vmovsd  (%r12,%rcx,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx,8)
    incq    %rcx
    jmp     .L3_loop
.L3_end:

    # 4. w += alpha * A * x
    # Use r9 as row index (0..n-1)
    xorl    %r9d, %r9d
.L4_row:
    cmpq    %r9, %rdi
    jle     .L4_end

    # dot = sum(A[i][j] * x[j])
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator

    # base row A[i]
    movq    %rsi, %rax
    imulq   %rdi, %r9
    addq    %r9, %rax
    movq    %r9, %r13             # save i*n

    xorl    %ecx, %ecx            # j
.L4_col:
    cmpl    %r15d, %ecx
    jge     .L4_tailvec
    vmovupd (%rax,%rcx,8), %ymm1
    vmovupd (%r11,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addl    $4, %ecx
    jmp     .L4_col
.L4_tailvec:
    # reduce ymm0 to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovddup %xmm0, %xmm0         # low

    # scalar tail
    cmpq    %rcx, %rdi
    jle     .L4_dot_done
.L4_tail:
    vmovsd  (%rax,%rcx,8), %xmm1
    vmovsd  (%r11,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rcx
    jmp     .L4_tail
.L4_dot_done:
    # w[i] += alpha * dot
    vmovsd  (%r10,%r13,8), %xmm1   # w[i]  (note r13 = i*n, but w has stride n? yes w is n elements)
    vfmadd132sd %xmm8, %xmm1, %xmm0
    vmovsd  %xmm0, (%r10,%r13,8)

    # i++
    movq    %r13, %r9
    incq    %r9
    jmp     .L4_row
.L4_end:

    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size gemver, .-gemver
