.globl gemm
.type gemm, @function
.size gemm, . - gemm

.text

gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15      # ni
    movq    %rsi, %r12      # nj
    movq    %rdx, %r13      # nk
    movq    %rcx, %r14      # C
    movq    %r8,  %rbx      # A
    movq    %r9,  %rbp      # B
    # xmm0 = alpha, xmm1 = beta

    vbroadcastsd %xmm1, %ymm5   # ymm5 = beta broadcast

    testq   %r15, %r15
    je      .Ldone

    movq    $0, %r11        # i = 0

.Louter:
    cmpq    %r15, %r11
    jge     .Ldone

    # c_row = C + i * nj * 8
    movq    %r11, %rcx
    imulq   %r12, %rcx
    salq    $3, %rcx
    leaq    (%r14, %rcx), %r10

    # a_row = A + i * nk * 8
    movq    %r11, %rcx
    imulq   %r13, %rcx
    salq    $3, %rcx
    leaq    (%rbx, %rcx), %r9

    # --- Scale c_row by beta: C[i][j] *= beta ---
    movq    %r10, %rsi
    movq    %r12, %rcx
    shrq    $2, %rcx        # rcx = nj / 4

.Lscale_vec:
    testq   %rcx, %rcx
    je      .Lscale_rem
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    addq    $32, %rsi
    decq    %rcx
    jmp     .Lscale_vec

.Lscale_rem:
    movq    %r12, %rax
    andq    $3, %rax        # rax = nj % 4
.Lscale_rem_loop:
    testq   %rax, %rax
    je      .Lk_start
    movsd   (%rsi), %xmm6
    mulsd   %xmm1, %xmm6
    movsd   %xmm6, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jmp     .Lscale_rem_loop

    # --- K loop: accumulate alpha * A[i][k] * B[k][j] into C[i][j] ---
.Lk_start:
    movq    %r13, %rdx              # rdx = nk (countdown)
    movq    %r12, %rcx
    salq    $3, %rcx               # rcx = nj * 8 (B row stride)
    movq    %rbp, %r8              # r8 = current B row pointer

.Lk_loop:
    testq   %rdx, %rdx
    je      .Lnext_i

    # Compute alpha * A[i][k], broadcast to ymm2
    movsd   (%r9), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm2

    # Inner j loop (vectorized by 4)
    movq    %r12, %rcx
    shrq    $2, %rcx        # rcx = nj / 4
    movq    %r10, %rsi      # rsi = C row walk

.Lj_vec:
    testq   %rcx, %rcx
    je      .Lj_rem
    vmovupd (%r8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rsi), %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    addq    $32, %rsi
    addq    $32, %r8
    decq    %rcx
    jmp     .Lj_vec

.Lj_rem:
    movq    %r12, %rax
    andq    $3, %rax        # rax = nj % 4
.Lj_rem_loop:
    testq   %rax, %rax
    je      .Lk_next
    movsd   (%r8), %xmm6
    mulsd   %xmm4, %xmm6
    movsd   (%rsi), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%rsi)
    addq    $8, %rsi
    addq    $8, %r8
    decq    %rax
    jmp     .Lj_rem_loop

.Lk_next:
    addq    $8, %r9         # advance a_row to next k
    addq    %rcx, %r8       # advance B row pointer
    decq    %rdx
    jmp     .Lk_loop

.Lnext_i:
    incq    %r11
    jmp     .Louter

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
