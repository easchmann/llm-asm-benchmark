    .text
    .globl gemver
    .type gemver, @function

gemver:
    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    # Stack layout now (relative to rsp):
    #   [rsp+56] = w
    #   [rsp+64] = x
    #   [rsp+72] = y
    #   [rsp+80] = z

    # Keep alpha/beta in registers that survive across the whole function
    movapd  %xmm0, %xmm8        # alpha
    movapd  %xmm1, %xmm9        # beta

    mov     %rdi, %r15          # n
    mov     %rsi, %rbx          # A
    mov     %rdx, %r12          # u1
    mov     %rcx, %r13          # v1
    mov     %r8,  %r14          # u2
    mov     %r9,  %rbp          # v2

    # -------------------------------------------------------------
    # Block 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # -------------------------------------------------------------
    xor     %rsi, %rsi          # i = 0
.block1_outer:
    cmp     %r15, %rsi
    jge     .block1_end

    movsd   (%r12,%rsi,8), %xmm2    # u1[i]
    movsd   (%r14,%rsi,8), %xmm3    # u2[i]

    mov     %rsi, %rax
    imul    %r15, %rax              # i*n
    lea     (%rbx,%rax,8), %rdx     # row pointer A + i*n*8

    xor     %rcx, %rcx              # j = 0
.block1_inner:
    cmp     %r15, %rcx
    jge     .block1_inner_end

    movsd   (%r13,%rcx,8), %xmm4    # v1[j]
    mulsd   %xmm2, %xmm4            # u1[i]*v1[j]
    movsd   (%rbp,%rcx,8), %xmm5    # v2[j]
    mulsd   %xmm3, %xmm5            # u2[i]*v2[j]
    addsd   %xmm5, %xmm4
    movsd   (%rdx,%rcx,8), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rdx,%rcx,8)

    inc     %rcx
    jmp     .block1_inner
.block1_inner_end:
    inc     %rsi
    jmp     .block1_outer
.block1_end:

    # -------------------------------------------------------------
    # Block 2: x[i] += beta * sum_j A[j][i]*y[j]
    # -------------------------------------------------------------
    mov     56+8(%rsp), %rdx        # x  (56 is base + 8 for w->x offset diff? use explicit)
    mov     64(%rsp), %rdx          # x
    mov     72(%rsp), %rsi          # y
    mov     %r15, %r10
    shl     $3, %r10                # n*8 (row stride in bytes)

    xor     %rdi, %rdi              # i = 0
.block2_outer:
    cmp     %r15, %rdi
    jge     .block2_end

    xorpd   %xmm2, %xmm2
    lea     (%rbx,%rdi,8), %r8      # pointer to A[0][i]
    xor     %rcx, %rcx              # j = 0
.block2_inner:
    cmp     %r15, %rcx
    jge     .block2_inner_end

    movsd   (%r8), %xmm3
    mulsd   (%rsi,%rcx,8), %xmm3
    addsd   %xmm3, %xmm2
    add     %r10, %r8
    inc     %rcx
    jmp     .block2_inner
.block2_inner_end:
    mulsd   %xmm9, %xmm2            # * beta
    movsd   (%rdx,%rdi,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%rdx,%rdi,8)

    inc     %rdi
    jmp     .block2_outer
.block2_end:

    # -------------------------------------------------------------
    # Block 3: x[i] += z[i]
    # -------------------------------------------------------------
    mov     64(%rsp), %rdx          # x
    mov     80(%rsp), %rsi          # z
    xor     %rdi, %rdi
.block3_loop:
    cmp     %r15, %rdi
    jge     .block3_end
    movsd   (%rdx,%rdi,8), %xmm2
    addsd   (%rsi,%rdi,8), %xmm2
    movsd   %xmm2, (%rdx,%rdi,8)
    inc     %rdi
    jmp     .block3_loop
.block3_end:

    # -------------------------------------------------------------
    # Block 4: w[i] += alpha * sum_j A[i][j]*x[j]
    # -------------------------------------------------------------
    mov     56(%rsp), %r11          # w
    mov     64(%rsp), %rdx          # x
    xor     %rsi, %rsi              # i = 0
.block4_outer:
    cmp     %r15, %rsi
    jge     .block4_end

    mov     %rsi, %rax
    imul    %r15, %rax
    lea     (%rbx,%rax,8), %r8      # row pointer A + i*n*8

    xorpd   %xmm2, %xmm2
    xor     %rcx, %rcx              # j = 0
.block4_inner:
    cmp     %r15, %rcx
    jge     .block4_inner_end

    movsd   (%r8,%rcx,8), %xmm3
    mulsd   (%rdx,%rcx,8), %xmm3
    addsd   %xmm3, %xmm2
    inc     %rcx
    jmp     .block4_inner
.block4_inner_end:
    mulsd   %xmm8, %xmm2            # * alpha
    movsd   (%r11,%rsi,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r11,%rsi,8)

    inc     %rsi
    jmp     .block4_outer
.block4_end:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemver, .-gemver
