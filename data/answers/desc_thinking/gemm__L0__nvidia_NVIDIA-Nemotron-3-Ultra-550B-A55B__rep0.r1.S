.text
.globl gemm
.type gemm, @function
gemm:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # C
    movq    %r8,  %rbx          # A
    movq    %r9,  %rbp          # B

    vbroadcastsd %xmm0, %ymm0   # alpha (broadcast to 4 lanes)
    vbroadcastsd %xmm1, %ymm1   # beta  (broadcast to 4 lanes)

    # Strides in bytes
    movq    %r13, %r10          # nj
    shlq    $3, %r10            # r10 = C_stride = nj * 8 (also B row stride)
    movq    %r14, %r11          # nk
    shlq    $3, %r11            # r11 = A_stride = nk * 8

    # Row pointers
    movq    %r15, %r8           # C_row
    movq    %rbx, %r9           # A_row

    movq    %r12, %rax          # save ni

    # ----------------------------------------------------------
    # Phase 1: C *= beta
    # ----------------------------------------------------------
    testq   %r12, %r12
    jz      .L_gemm_setup

.L_scale_outer:
    movq    %r8, %rdx
    movq    %r13, %rcx

    cmpq    $4, %rcx
    jl      .L_scale_remainder
.L_scale_vector:
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .L_scale_vector

.L_scale_remainder:
    testq   %rcx, %rcx
    jz      .L_scale_next_row
.L_scale_scalar:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rdx
    decq    %rcx
    jnz     .L_scale_scalar

.L_scale_next_row:
    addq    %r10, %r8
    decq    %r12
    jnz     .L_scale_outer

    # ----------------------------------------------------------
    # Phase 2: C += alpha * A * B
    # ----------------------------------------------------------
.L_gemm_setup:
    movq    %rax, %r12          # ni
    movq    %r15, %r8           # C_row
    movq    %rbx, %r9           # A_row

.L_gemm_outer:
    movq    %rbp, %rdx          # B_row = B base
    movq    %r14, %rcx          # k counter = nk
    testq   %rcx, %rcx
    jz      .L_gemm_next_row

.L_gemm_k_loop:
    vmovsd  (%r9), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2     # ymm2 = alpha * A_ik

    # Inner loop over j
    movq    %r8, %rsi           # C pointer
    movq    %rdx, %rdi          # B pointer
    movq    %r13, %rax          # column counter = nj

    cmpq    $4, %rax
    jl      .L_gemm_j_remainder
.L_gemm_j_vector:
    vmovupd (%rdi), %ymm3       # B
    vmovupd (%rsi), %ymm4       # C
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%rsi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .L_gemm_j_vector

.L_gemm_j_remainder:
    testq   %rax, %rax
    jz      .L_gemm_k_next
.L_gemm_j_scalar:
    vmovsd  (%rdi), %xmm3
    vmovsd  (%rsi), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, (%rsi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .L_gemm_j_scalar

.L_gemm_k_next:
    addq    $8, %r9             # next A element in row
    addq    %r10, %rdx          # next B row
    decq    %rcx
    jnz     .L_gemm_k_loop

.L_gemm_next_row:
    addq    %r10, %r8           # next C row
    # A_row (%r9) already points to next row after k-loop
    decq    %r12
    jnz     .L_gemm_outer

    # ----------------------------------------------------------
    # Epilogue
    # ----------------------------------------------------------
.L_exit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
