    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r15          # nk
    movq    %rcx, %r14          # nl
    movq    %r8,  %rbx          # nm

    # E = A * B
    movq    %r9, %rdi           # current E row
    movq    16(%rbp), %rsi      # current A row
    movq    24(%rbp), %r8       # B
    movq    %r12, %rax          # output rows remaining
    movq    %r13, %r11
    andq    $-4, %r11           # nj rounded down to a multiple of 4

.LE_row:
    xorl    %ecx, %ecx          # j = 0
    cmpq    %r11, %rcx
    jae     .LE_scalar_check

.LE_vector:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx          # k = 0
    leaq    (%r8,%rcx,8), %r10  # &B[0][j]

.LE_vector_k:
    vbroadcastsd (%rsi,%rdx,8), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    incq    %rdx
    leaq    (%r10,%r13,8), %r10 # advance one B row
    cmpq    %r15, %rdx
    jb      .LE_vector_k

    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jb      .LE_vector

.LE_scalar_check:
    cmpq    %r13, %rcx
    jae     .LE_row_done

.LE_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
    leaq    (%r8,%rcx,8), %r10

.LE_scalar_k:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rdx
    leaq    (%r10,%r13,8), %r10
    cmpq    %r15, %rdx
    jb      .LE_scalar_k

    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r13, %rcx
    jb      .LE_scalar

.LE_row_done:
    leaq    (%rdi,%r13,8), %rdi # next E row
    leaq    (%rsi,%r15,8), %rsi # next A row
    decq    %rax
    jne     .LE_row

    # F = C * D
    movq    32(%rbp), %rdi      # current F row
    movq    40(%rbp), %rsi      # current C row
    movq    48(%rbp), %r8       # D
    movq    %r13, %rax          # nj output rows
    movq    %r14, %r11
    andq    $-4, %r11           # nl rounded down to a multiple of 4

.LF_row:
    xorl    %ecx, %ecx
    cmpq    %r11, %rcx
    jae     .LF_scalar_check

.LF_vector:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
    leaq    (%r8,%rcx,8), %r10  # &D[0][j]

.LF_vector_k:
    vbroadcastsd (%rsi,%rdx,8), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    incq    %rdx
    leaq    (%r10,%r14,8), %r10 # advance one D row
    cmpq    %rbx, %rdx
    jb      .LF_vector_k

    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jb      .LF_vector

.LF_scalar_check:
    cmpq    %r14, %rcx
    jae     .LF_row_done

.LF_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
    leaq    (%r8,%rcx,8), %r10

.LF_scalar_k:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rdx
    leaq    (%r10,%r14,8), %r10
    cmpq    %rbx, %rdx
    jb      .LF_scalar_k

    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r14, %rcx
    jb      .LF_scalar

.LF_row_done:
    leaq    (%rdi,%r14,8), %rdi # next F row
    leaq    (%rsi,%rbx,8), %rsi # next C row
    decq    %rax
    jne     .LF_row

    # G = E * F
    movq    56(%rbp), %rdi      # current G row
    movq    %r9, %rsi           # current E row
    movq    32(%rbp), %r8       # F
    movq    %r12, %rax          # ni output rows
    movq    %r14, %r11
    andq    $-4, %r11

.LG_row:
    xorl    %ecx, %ecx
    cmpq    %r11, %rcx
    jae     .LG_scalar_check

.LG_vector:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %edx, %edx
    leaq    (%r8,%rcx,8), %r10  # &F[0][j]

.LG_vector_k:
    vbroadcastsd (%rsi,%rdx,8), %ymm1
    vmovupd (%r10), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    incq    %rdx
    leaq    (%r10,%r14,8), %r10 # advance one F row
    cmpq    %r13, %rdx
    jb      .LG_vector_k

    vmovupd %ymm0, (%rdi,%rcx,8)
    addq    $4, %rcx
    cmpq    %r11, %rcx
    jb      .LG_vector

.LG_scalar_check:
    cmpq    %r14, %rcx
    jae     .LG_row_done

.LG_scalar:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %edx, %edx
    leaq    (%r8,%rcx,8), %r10

.LG_scalar_k:
    vmovsd  (%rsi,%rdx,8), %xmm1
    vmovsd  (%r10), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rdx
    leaq    (%r10,%r14,8), %r10
    cmpq    %r13, %rdx
    jb      .LG_scalar_k

    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r14, %rcx
    jb      .LG_scalar

.LG_row_done:
    leaq    (%rdi,%r14,8), %rdi # next G row
    leaq    (%rsi,%r13,8), %rsi # next E row
    decq    %rax
    jne     .LG_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
