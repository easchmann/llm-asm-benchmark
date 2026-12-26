    .text
    .globl trmm
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
trmm:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to stable registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B

    # Compute strides (bytes)
    movq    %r12, %rax
    shlq    $3, %rax            # m*8
    movq    %rax, %rbx          # a_stride = m*8
    movq    %r13, %rax
    shlq    $3, %rax            # n*8
    movq    %rax, %rbp          # b_stride = n*8

    # Broadcast alpha to ymm14
    vbroadcastsd %xmm0, %ymm14  # ymm14 = [alpha, alpha, alpha, alpha]

    # i = 0
    xorq    %r8, %r8

.L_i_loop:
    cmpq    %r12, %r8
    jge     .L_done

    # Compute B_row_base = B + i * b_stride
    movq    %r8, %rax
    imulq   %rbp, %rax
    addq    %r15, %rax          # rax = &B[i*n]

    # j = 0
    xorl    %r9d, %r9d

    # Number of 4-element blocks: n/4
    movq    %r13, %rcx
    shrq    $2, %rcx            # rcx = n/4

    # ---------- Vector loop over blocks of 4 columns ----------
.L_j_vec_loop:
    testq   %rcx, %rcx
    jz      .L_j_scalar_loop

    # Load acc = B[i*n + j .. j+3]
    vmovupd (%rax, %r9, 8), %ymm0

    # Set up pointers for k = i+1:
    #   a_ptr = A + i*8 + (i+1)*a_stride
    #   b_ptr = B + (i+1)*b_stride + j*8
    leaq    (%r14, %r8, 8), %rsi       # A + i*8
    movq    %r8, %rdi
    incq    %rdi                       # i+1
    imulq   %rbx, %rdi
    addq    %rdi, %rsi                 # a_ptr

    movq    %r15, %r11
    movq    %r8, %rdi
    incq    %rdi                       # i+1
    imulq   %rbp, %rdi
    addq    %rdi, %r11                 # B + (i+1)*b_stride
    leaq    (%r11, %r9, 8), %r11       # + j*8

    # k = i+1
    leaq    1(%r8), %r10

.L_k_vec_loop:
    cmpq    %r12, %r10
    jge     .L_k_vec_done

    # Load a = *a_ptr, broadcast to ymm1
    vmovsd  (%rsi), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # Load b = *b_ptr
    vmovupd (%r11), %ymm2
    # acc += a*b
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # Advance pointers
    addq    %rbx, %rsi          # a_ptr += a_stride
    addq    %rbp, %r11          # b_ptr += b_stride
    incq    %r10
    jmp     .L_k_vec_loop

.L_k_vec_done:
    # scale by alpha
    vmulpd  %ymm14, %ymm0, %ymm0
    # store back
    vmovupd %ymm0, (%rax, %r9, 8)

    # Advance j by 4, decrease block count
    addq    $4, %r9
    decq    %rcx
    jmp     .L_j_vec_loop

    # ---------- Scalar loop for remaining columns ----------
.L_j_scalar_loop:
    cmpq    %r13, %r9
    jge     .L_next_i

    # acc = B[i*n + j]
    vmovsd  (%rax, %r9, 8), %xmm0

    # Set up pointers (same as before, but scalar)
    leaq    (%r14, %r8, 8), %rsi       # A + i*8
    movq    %r8, %rdi
    incq    %rdi
    imulq   %rbx, %rdi
    addq    %rdi, %rsi                 # a_ptr

    movq    %r15, %r11
    movq    %r8, %rdi
    incq    %rdi
    imulq   %rbp, %rdi
    addq    %rdi, %r11                 # B + (i+1)*b_stride
    leaq    (%r11, %r9, 8), %r11       # + j*8

    leaq    1(%r8), %r10               # k = i+1

.L_k_scalar_loop:
    cmpq    %r12, %r10
    jge     .L_k_scalar_done

    vmovsd  (%rsi), %xmm1
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    addq    %rbx, %rsi
    addq    %rbp, %r11
    incq    %r10
    jmp     .L_k_scalar_loop

.L_k_scalar_done:
    # scale by alpha
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%rax, %r9, 8)

    incq    %r9
    jmp     .L_j_scalar_loop

.L_next_i:
    incq    %r8
    jmp     .L_i_loop

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
