    .text
    .globl mm2
mm2:
    # Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $64, %rsp               # allocate local space

    # Save floating arguments alpha, beta
    movsd   %xmm0, (%rsp)           # alpha at rsp+0
    movsd   %xmm1, 8(%rsp)          # beta at rsp+8

    # Save integer arguments (dimensions)
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl

    # Save pointers
    movq    %r8,  16(%rsp)          # tmp
    movq    %r9,  24(%rsp)          # A
    movq    16(%rbp), %r10
    movq    %r10, 32(%rsp)          # B
    movq    24(%rbp), %r10
    movq    %r10, 40(%rsp)          # C
    movq    32(%rbp), %r10
    movq    %r10, 48(%rsp)          # D

    # ============================================
    # Phase 1: tmp = alpha * (A * B)
    # ============================================
    movq    16(%rsp), %r8           # tmp
    movq    24(%rsp), %r9           # A
    movq    32(%rsp), %r10          # B

    xorl    %ebx, %ebx              # i = 0
.L1_i_loop:
    cmpq    %r12, %rbx
    jge     .L1_done

    # Compute tmp_row = tmp + i*nj*8
    movq    %rbx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    %r8, %rax
    movq    %rax, %rsi              # rsi = tmp_row

    # Compute A_row = A + i*nk*8
    movq    %rbx, %rax
    imulq   %r14, %rax
    shlq    $3, %rax
    addq    %r9, %rax               # rax = A_row

    # ---- k=0 initialization ----
    movsd   (%rax), %xmm0           # A[i][0]
    mulsd   (%rsp), %xmm0           # alpha * A[i][0]
    vbroadcastsd %xmm0, %ymm0       # broadcast a0

    movq    %r10, %rdi              # rdi = B_row (k=0)

    # Vector part over j (nj / 4 groups)
    movq    %r13, %rax
    andq    $-4, %rax
    shlq    $3, %rax                # vector_bytes = (nj & ~3) * 8
    movq    %rax, %r11
    xorl    %edx, %edx
    testq   %r11, %r11
    jz      .L1_k0_scalar_start
.L1_k0_vec:
    cmpq    %r11, %rdx
    jge     .L1_k0_vec_done
    vmovupd (%rdi, %rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi, %rdx)
    addq    $32, %rdx
    jmp     .L1_k0_vec
.L1_k0_vec_done:

.L1_k0_scalar_start:
    # Scalar remainder
    movq    %r13, %rax
    shlq    $3, %rax                # nj*8
    cmpq    %rax, %rdx
    jge     .L1_k0_scalar_done
.L1_k0_scalar:
    movsd   (%rdi, %rdx), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi, %rdx)
    addq    $8, %rdx
    cmpq    %rax, %rdx
    jl      .L1_k0_scalar
.L1_k0_scalar_done:

    # ---- Loop k = 1 .. nk-1 ----
    movl    $1, %ecx                # k = 1
    cmpq    %r14, %rcx
    jge     .L1_next_i              # if nk <= 1, skip

.L1_k_loop:
    # ak = alpha * A[i][k]
    movq    %rbx, %rax
    imulq   %r14, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    addq    %r9, %rax               # address of A[i][k]
    movsd   (%rax), %xmm3
    mulsd   (%rsp), %xmm3           # alpha * A[i][k]
    vbroadcastsd %xmm3, %ymm3

    # B_row = B + k*nj*8
    movq    %rcx, %rdi
    imulq   %r13, %rdi
    shlq    $3, %rdi
    addq    %r10, %rdi

    # Vector part over j
    movq    %r13, %rax
    andq    $-4, %rax
    shlq    $3, %rax
    movq    %rax, %r11
    xorl    %edx, %edx
    testq   %r11, %r11
    jz      .L1_k_scalar_start
.L1_k_vec:
    cmpq    %r11, %rdx
    jge     .L1_k_vec_done
    vmovupd (%rdi, %rdx), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%rsi, %rdx), %ymm4, %ymm4
    vmovupd %ymm4, (%rsi, %rdx)
    addq    $32, %rdx
    jmp     .L1_k_vec
.L1_k_vec_done:

.L1_k_scalar_start:
    # Scalar remainder
    movq    %r13, %rax
    shlq    $3, %rax
    cmpq    %rax, %rdx
    jge     .L1_k_scalar_done
.L1_k_scalar:
    movsd   (%rdi, %rdx), %xmm4
    mulsd   %xmm3, %xmm4
    addsd   (%rsi, %rdx), %xmm4
    movsd   %xmm4, (%rsi, %rdx)
    addq    $8, %rdx
    cmpq    %rax, %rdx
    jl      .L1_k_scalar
.L1_k_scalar_done:

    incq    %rcx
    cmpq    %r14, %rcx
    jl      .L1_k_loop

.L1_next_i:
    incq    %rbx
    jmp     .L1_i_loop
.L1_done:

    # ============================================
    # Phase 2: D = beta * D + (tmp * C)
    # ============================================
    movq    16(%rsp), %r8           # tmp
    movq    40(%rsp), %r9           # C
    movq    48(%rsp), %r10          # D

    xorl    %ebx, %ebx              # i = 0
.L2_i_loop:
    cmpq    %r12, %rbx
    jge     .L2_done

    # D_row = D + i*nl*8
    movq    %rbx, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    addq    %r10, %rax
    movq    %rax, %rdi              # rdi = D_row

    # tmp_row = tmp + i*nj*8
    movq    %rbx, %rax
    imulq   %r13, %rax
    shlq    $3, %rax
    addq    %r8, %rax
    movq    %rax, %rsi              # rsi = tmp_row

    # Scale D_row by beta (vectorized over l)
    movsd   8(%rsp), %xmm5
    vbroadcastsd %xmm5, %ymm5

    movq    %r15, %rax
    andq    $-4, %rax
    shlq    $3, %rax
    movq    %rax, %r11
    xorl    %edx, %edx
    testq   %r11, %r11
    jz      .L2_scale_scalar_start
.L2_scale_vec:
    cmpq    %r11, %rdx
    jge     .L2_scale_vec_done
    vmovupd (%rdi, %rdx), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %rdx)
    addq    $32, %rdx
    jmp     .L2_scale_vec
.L2_scale_vec_done:

.L2_scale_scalar_start:
    movq    %r15, %rax
    shlq    $3, %rax
    cmpq    %rax, %rdx
    jge     .L2_scale_scalar_done
.L2_scale_scalar:
    movsd   (%rdi, %rdx), %xmm0
    mulsd   %xmm5, %xmm0
    movsd   %xmm0, (%rdi, %rdx)
    addq    $8, %rdx
    cmpq    %rax, %rdx
    jl      .L2_scale_scalar
.L2_scale_scalar_done:

    # Loop over j = 0 .. nj-1
    xorl    %ecx, %ecx              # j = 0
.L2_j_loop:
    cmpq    %r13, %rcx
    jge     .L2_next_i

    # t = tmp_row[j]
    movsd   (%rsi, %rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row = C + j*nl*8
    movq    %rcx, %rax
    imulq   %r15, %rax
    shlq    $3, %rax
    addq    %r9, %rax
    movq    %rax, %r11              # r11 = C_row

    # Vector part over l
    movq    %r15, %rax
    andq    $-4, %rax
    shlq    $3, %rax
    movq    %rax, %r8               # save vector_bytes (we can reuse r8 now, tmp no longer needed)
    xorl    %edx, %edx
    testq   %r8, %r8
    jz      .L2_vec_add_scalar_start
.L2_vec_add:
    cmpq    %r8, %rdx
    jge     .L2_vec_add_done
    vmovupd (%r11, %rdx), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%rdi, %rdx), %ymm1, %ymm1
    vmovupd %ymm1, (%rdi, %rdx)
    addq    $32, %rdx
    jmp     .L2_vec_add
.L2_vec_add_done:

.L2_vec_add_scalar_start:
    movq    %r15, %rax
    shlq    $3, %rax
    cmpq    %rax, %rdx
    jge     .L2_vec_add_scalar_done
.L2_vec_add_scalar:
    movsd   (%r11, %rdx), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   (%rdi, %rdx), %xmm1
    movsd   %xmm1, (%rdi, %rdx)
    addq    $8, %rdx
    cmpq    %rax, %rdx
    jl      .L2_vec_add_scalar
.L2_vec_add_scalar_done:

    incq    %rcx
    jmp     .L2_j_loop

.L2_next_i:
    incq    %rbx
    jmp     .L2_i_loop
.L2_done:

    # Epilogue
    addq    $64, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
