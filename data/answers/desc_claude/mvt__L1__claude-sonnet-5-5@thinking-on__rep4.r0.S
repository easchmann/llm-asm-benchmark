    .text
    .globl mvt
    .type mvt, @function
mvt:
    pushq   %rbx
    pushq   %r12

    # ---- Part 1: x1[i] += dot(A[i,:], y_1) ----
    xorq    %r10, %r10              # i
    movq    %r9, %rbx               # row pointer
.L1_row:
    cmpq    %rdi, %r10
    jge     .L1_done
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11              # j
.L1_vec:
    leaq    4(%r11), %r12
    cmpq    %rdi, %r12
    jg      .L1_red
    vmovupd (%rbx,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    movq    %r12, %r11
    jmp     .L1_vec
.L1_red:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.L1_tail:
    cmpq    %rdi, %r11
    jge     .L1_store
    vmovsd  (%rbx,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .L1_tail
.L1_store:
    vaddsd  (%rsi,%r10,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rsi,%r10,8)
    movq    %rdi, %r12
    shlq    $3, %r12
    addq    %r12, %rbx
    incq    %r10
    jmp     .L1_row
.L1_done:

    # ---- Part 2: x2[i] += sum_j A[j][i]*y_2[j] ----
    xorq    %r10, %r10              # j (row)
    movq    %r9, %rbx
.L2_row:
    cmpq    %rdi, %r10
    jge     .L2_done
    vbroadcastsd (%r8,%r10,8), %ymm2
    xorq    %r11, %r11              # i
.L2_vec:
    leaq    4(%r11), %r12
    cmpq    %rdi, %r12
    jg      .L2_tail
    vmulpd  (%rbx,%r11,8), %ymm2, %ymm1
    vaddpd  (%rdx,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rdx,%r11,8)
    movq    %r12, %r11
    jmp     .L2_vec
.L2_tail:
    cmpq    %rdi, %r11
    jge     .L2_next
    vmovsd  (%rbx,%r11,8), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  (%rdx,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx,%r11,8)
    incq    %r11
    jmp     .L2_tail
.L2_next:
    movq    %rdi, %r12
    shlq    $3, %r12
    addq    %r12, %rbx
    incq    %r10
    jmp     .L2_row
.L2_done:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
