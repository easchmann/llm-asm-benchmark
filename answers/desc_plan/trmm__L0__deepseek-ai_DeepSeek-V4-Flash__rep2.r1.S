    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    vbroadcastsd %xmm0, %ymm0   # ymm0 = alpha broadcast

    xorl    %eax, %eax          # i = 0

.L_i_loop:
    cmpq    %r12, %rax
    jge     .L_done

    # addrB_i = B + i*n*8
    movq    %rax, %rbx
    imulq   %r13, %rbx
    leaq    (%r15,%rbx,8), %rbp # rbp = &B[i][0]

    xorl    %ecx, %ecx          # j = 0

.L_j_vec:
    # check if j+4 <= n
    leaq    4(%rcx), %rdx
    cmpq    %r13, %rdx
    jg      .L_j_scalar

    # load B[i][j..j+3] into ymm1
    vmovupd (%rbp), %ymm1

    # k = i+1
    leaq    1(%rax), %r8        # r8 = k
    # addrA_k = A + (k*m + i)*8
    movq    %r8, %r9
    imulq   %r12, %r9           # k*m
    addq    %rax, %r9           # + i
    leaq    (%r14,%r9,8), %r9   # r9 = &A[k*m+i]

    # addrB_k = B + (k*n + j)*8
    movq    %r8, %r10
    imulq   %r13, %r10          # k*n
    addq    %rcx, %r10          # + j
    leaq    (%r15,%r10,8), %r10 # r10 = &B[k*n+j]

    # strides
    movq    %r12, %r11
    shlq    $3, %r11            # r11 = m*8 (A row stride)
    movq    %r13, %rdx
    shlq    $3, %rdx            # rdx = n*8 (B row stride)

.L_k_vec:
    cmpq    %r12, %r8
    jge     .L_k_vec_done

    vbroadcastsd (%r9), %ymm2   # ymm2 = A[k*m+i]
    vfmadd231pd (%r10), %ymm2, %ymm1

    addq    %r11, %r9           # A next row
    addq    %rdx, %r10          # B next row
    incq    %r8
    jmp     .L_k_vec

.L_k_vec_done:
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rbp)

    addq    $32, %rbp           # next 4 j's
    addq    $4, %rcx
    jmp     .L_j_vec

.L_j_scalar:
    cmpq    %r13, %rcx
    jge     .L_next_i

.L_j_scalar_loop:
    # compute &B[i*n+j]
    movq    %rax, %r8
    imulq   %r13, %r8
    addq    %rcx, %r8
    leaq    (%r15,%r8,8), %r8   # r8 = &B[i*n+j]

    vmovsd  (%r8), %xmm1        # xmm1 = B[i*n+j]

    # k = i+1
    leaq    1(%rax), %r9        # r9 = k
    # addrA_k = A + (k*m+i)*8
    movq    %r9, %r10
    imulq   %r12, %r10
    addq    %rax, %r10
    leaq    (%r14,%r10,8), %r10 # r10 = &A[k*m+i]

    # addrB_k = B + (k*n+j)*8
    movq    %r9, %r11
    imulq   %r13, %r11
    addq    %rcx, %r11
    leaq    (%r15,%r11,8), %r11 # r11 = &B[k*n+j]

    # strides
    movq    %r12, %rdx
    shlq    $3, %rdx            # m*8
    movq    %r13, %rbx
    shlq    $3, %rbx            # n*8

.L_k_scalar:
    cmpq    %r12, %r9
    jge     .L_k_scalar_done

    vmovsd  (%r10), %xmm2       # A[k*m+i]
    vmovsd  (%r11), %xmm3       # B[k*n+j]
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    addq    %rdx, %r10          # A next row
    addq    %rbx, %r11          # B next row
    incq    %r9
    jmp     .L_k_scalar

.L_k_scalar_done:
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8)        # store result

    incq    %rcx
    jmp     .L_j_scalar

.L_next_i:
    incq    %rax
    jmp     .L_i_loop

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
