.section .text
.globl gemm
.type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# Registers per System V AMD64 ABI:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   r8 = C, r9 = A
#   [rsp+8] = B (8-byte stack slot)
gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save scalar arguments
    movq    %rdi, %r14        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r12        # nk
    movq    %r8,  %r15        # C
    movq    %r9,  %rbx        # A
    movq    16(%rbp), %r10    # B (from stack)

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha * 4
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta  * 4

    # Precompute strides in bytes
    movq    %r13, %rax
    shlq    $3, %rax              # nj * 8 = C_row_stride
    movq    %rax, %r11            # r11 = C_row_stride

    movq    %r12, %rax
    shlq    $3, %rax              # nk * 8 = A_row_stride
    movq    %rax, %r8             # r8 = A_row_stride

    movq    %r13, %rax
    shlq    $3, %rax              # nj * 8 = B_row_stride
    movq    %rax, %r9             # r9 = B_row_stride

    # ============================================================
    # Outer loop over i (rows of C and A)
    # ============================================================
    xorq    %rcx, %rcx            # i = 0
.L_outer_i:
    cmpq    %r14, %rcx
    jge     .L_done

    # Pointers for current row
    movq    %r15, %rdi            # C_row = C + i * nj
    leaq    (%r15,%rcx,8), %rdi
    imulq   %r13, %rcx, %rax
    addq    %r15, %rdi            # C_row = C + i * nj

    movq    %rbx, %rsi            # A_row = A + i * nk
    imulq   %r12, %rcx, %rax
    addq    %rbx, %rsi            # A_row = A + i * nk

    # ------------------------------------------------------------
    # Scale C[i][:] by beta (vectorized, 4 doubles per iteration)
    # ------------------------------------------------------------
    xorq    %rax, %rax            # j = 0
.L_scale_j:
    leaq    (%rdi,%rax), %rdx     # &C[i][j]
    cmpq    %r13, %rax
    jge     .L_scale_done

    # Process 4 doubles at a time
    subq    $4, %r13
    cmpq    %r13, %rax
    jg      .L_scale_tail

.L_scale_vec:
    vmovupd (%rdx), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .L_scale_vec

    addq    $4, %r13              # restore nj
.L_scale_tail:
    cmpq    %r13, %rax
    jge     .L_scale_done
    # Scalar tail
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx)
    addq    $8, %rdx
    addq    $1, %rax
    jmp     .L_scale_tail

.L_scale_done:
    addq    $4, %r13              # ensure nj restored (if sub was done)

    # ------------------------------------------------------------
    # K-loop: accumulate alpha * A[i][k] * B[k][:] into C[i][:]
    # ------------------------------------------------------------
    xorq    %rbp, %rbp            # k = 0
.L_k_loop:
    cmpq    %r12, %rbp
    jge     .L_k_done

    # Load A[i][k] (scalar) and broadcast to ymm
    vmovsd  (%rsi,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2     # ymm2 = A[i][k] * 4

    # Pointer to B[k][:]
    leaq    (%r10,%rbp,8), %rdx
    imulq   %r13, %rbp, %rax
    addq    %r10, %rdx            # B_row = B + k * nj

    # Inner loop over j (vectorized by 4)
    xorq    %rax, %rax            # j = 0
.L_j_loop:
    leaq    (%rdi,%rax), %rcx     # &C[i][j]
    cmpq    %r13, %rax
    jge     .L_j_done

    subq    $4, %r13
    cmpq    %r13, %rax
    jg      .L_j_tail

.L_j_vec:
    vmovupd (%rdx), %ymm3         # B[k][j:j+4]
    vmovupd (%rcx), %ymm4         # C[i][j:j+4]
    vfmadd231pd %ymm0, %ymm2, %ymm3   # ymm3 = alpha * A[i][k] * B[k][j] + B[k][j] (wrong)
    # Correct: ymm3 = alpha * A[i][k] * B[k][j]
    vmulpd  %ymm0, %ymm2, %ymm5   # ymm5 = alpha * A[i][k]
    vmulpd  %ymm5, %ymm3, %ymm3   # ymm3 = alpha * A[i][k] * B[k][j]
    vaddpd  %ymm3, %ymm4, %ymm4   # C += ...
    vmovupd %ymm4, (%rcx)
    addq    $32, %rdx
    addq    $32, %rcx
    addq    $4, %rax
    cmpq    %r13, %rax
    jl      .L_j_vec

    addq    $4, %r13              # restore nj
.L_j_tail:
    cmpq    %r13, %rax
    jge     .L_j_done
    # Scalar tail
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm5
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    $8, %rdx
    addq    $8, %rcx
    addq    $1, %rax
    jmp     .L_j_tail

.L_j_done:
    addq    $4, %r13              # ensure nj restored
    addq    $1, %rbp
    jmp     .L_k_loop

.L_k_done:
    addq    $1, %rcx
    jmp     .L_outer_i

.L_done:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
