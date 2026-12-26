    .text
    .globl gemm
    .p2align 4

    # void gemm(long ni, long nj, long nk, double alpha, double beta,
    #           double *C, const double *A, const double *B)
    #
    # System V x86-64 calling convention:
    #   %rdi = ni, %rsi = nj, %rdx = nk, %rcx = alpha (double), %r8 = beta (double)
    #   %r9 = C, [rsp+0] = A, [rsp+8] = B
    #
    # C = alpha * A * B + beta * C
    # A: ni x nk, B: nk x nj, C: ni x nj, row-major

    .intel_syntax noprefix
    .code64

    # Entry: rsp is 8 mod 16 (due to return address pushed by call)
    # Save callee-saved registers: rbx, r12, r13, r14, r15
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    # After 5 pushes (40 bytes): rsp % 16 = (8 - 40) % 16 = 0. Aligned.

    # Load arguments
    mov    %rdi, %r15        # ni
    mov    %rsi, %rbx        # nj
    mov    %rdx, %rdx        # nk (keep in %rdx)
    mov    %r9, %r14         # baseC

    # Load A and B from stack
    mov    (%rsp), %r12      # baseA
    mov    8(%rsp), %r13     # baseB

    # Spill alpha (%rcx) and beta (%r8) to stack as doubles
    movq   %rcx, -8(%rsp)    # alpha
    movq   %r8,  -16(%rsp)   # beta

    # Broadcast to YMM
    vbroadcastsd %ymm14, -8(%rsp)    # ymm14 = alpha
    vbroadcastsd %ymm15, -16(%rsp)   # ymm15 = beta

    # Main loop: for i = 0 to ni-1
    xor    %rax, %rax

.Li_loop:
    # rowA_base = baseA + i * nk * 8
    mov    %rdx, %r11
    imul   %rax, %r11
    shl    $3, %r11
    lea    (%r12, %r11), %r10     # %r10 = rowA_base

    # rowC_base = baseC + i * nj * 8
    mov    %rbx, %r11
    imul   %rax, %r11
    shl    $3, %r11
    lea    (%r14, %r11), %r11     # %r11 = rowC_base

    # j_block loop: for jb = 0; jb < nj; jb += 4
    xor    %rsi, %rsi

.Lj_loop:
    cmp    %rbx, %rsi
    jae    .Lnext_i

    # Determine block size: min(4, nj - jb)
    mov    %rbx, %r10
    sub    %rsi, %r10             # %r10 = nj - jb
    cmp    $4, %r10
    jae    .Lblock_full

    # Tail: r = nj - jb (1, 2, or 3)
    and    %k1, %k1
    cmp    $1, %r10
    je     .Lset_mask_1
    cmp    $2, %r10
    je     .Lset_mask_2
    or     $7, %k1                # r = 3
    jmp    .Lk_loop_start

.Lset_mask_1:
    or     $1, %k1
    jmp    .Lk_loop_start

.Lset_mask_2:
    or     $3, %k1
    jmp    .Lk_loop_start

.Lblock_full:
    or     $15, %k1

.Lk_loop_start:
    # ymm_acc = 0
    vpxor  %ymm0, %ymm0, %ymm0

    # k loop: for k = 0 to nk-1
    xor    %r10, %r10             # %r10 = k

.Lk_loop:
    # Load a_val = A[rowA_base + k]
    # Address: %r10 (rowA_base) + %r10(k) * 8
    # Use scaled addressing: we need k*8
    # Let's use a temp register for k
    mov    %r10, %rax
    shl    $3, %rax
    lea    (%r10, %rax), %rax     # rax = rowA_base + k*8
    movsd  (%rax), %xmm1          # load a_val

    # Broadcast a_val
    vbroadcastsd %ymm2, %xmm1     # ymm2 = a_val broadcast

    # Compute B pointer: baseB + k * nj * 8 + jb * 8
    # k * nj * 8
    mov    %rbx, %rax
    imul   %r10, %rax
    shl    $3, %rax
    # jb * 8
    mov    %rsi, %r11
    shl    $3, %r11
    lea    (%r13, %rax, %r11), %rax   # rax = baseB + k*nj*8 + jb*8

    # Load ymm_b from rax, masked by k1
    vmovupd %ymm3, %rax {k1} {z}   # masked load, zero-fill

    # FMA: ymm_acc += ymm_a * ymm_b
    vfmadd231pd %ymm0, %ymm2, %ymm3

    # Next k
    add    $1, %r10
    cmp    %rdx, %r10
    jl     .Lk_loop

    # After k loop: ymm0 holds sum of A[i][k]*B[k][jb..jb+3] for all k
    # Load C[rowC_base + jb*8]
    mov    %rsi, %rax
    shl    $3, %rax
    lea    (%r11, %rax), %rax     # rax = rowC_base + jb*8

    # Load ymm_c masked
    vmovupd %ymm4, %rax {k1} {z}

    # result = alpha * ymm_acc + beta * ymm_c
    # ymm5 = alpha * ymm0
    vmulpd   %ymm5, %ymm14, %ymm0
    # ymm5 += beta * ymm4
    vfmadd231pd %ymm5, %ymm15, %ymm4

    # Store result masked
    vmovupd %rax {k1}, %ymm5

    # Next j_block
    add    $4, %rsi
    jmp    .Lj_loop

.Lnext_i:
    # Next i
    add    $1, %rax
    cmp    %r15, %rax
    jl     .Li_loop

    # Epilogue
    add    $40, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret
