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

    # Precompute nj*8 for scaling
    movq    %r13, %rax
    shlq    $3, %rax              # rax = nj * 8
    movq    %rax, %r11            # r11 = C_row_stride_bytes = nj * 8

    # ============================================================
    # Outer loop over i (rows of C and A)
    # ============================================================
    xorq    %rcx, %rcx            # i = 0
.L_outer_i:
    cmpq    %r14, %rcx
    jge     .L_done

    # Pointers for current row
    movq    %r15, %rdi            # C_row = C + i * nj
    imulq   %r13, %rcx, %rax
    addq    %r15, %rdi            # C_row = C + i * nj

    movq    %rbx, %rsi            # A_row = A + i * nk
    imulq   %r12, %rcx, %rax
    addq    %rbx, %rsi            # A_row = A + i * nk

    # ------------------------------------------------------------
    # Scale C[i][:] by beta (vectorized, 4 doubles per iteration)
    # ------------------------------------------------------------
    xorq    %rax, %rax            # j = 0
    movq    %r13, %rdx            # rdx = nj (loop counter)
    subq    $4, %rdx
    jl      .L_scale_tail_entry   # nj < 4

.L_scale_vec:
    vmovupd (%rdi,%rax), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi,%rax)
    addq    $32, %rax
    subq    $4, %rdx
    jge     .L_scale_vec

.L_scale_tail_entry:
    addq    $4, %rdx
    jle     .L_k_loop_setup       # no tail
    # Scalar tail
    movq    %rdx, %rcx
.L_scale_tail:
    vmovsd  (%rdi,%rax), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi,%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .L_scale_tail

.L_k_loop_setup:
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
    vmulpd  %ymm0, %ymm2, %ymm2   # ymm2 = alpha * A[i][k] * 4

    # Pointer to B[k][:]
    movq    %r10, %rdx
    imulq   %r13, %rbp, %rax
    addq    %r10, %rdx            # B_row = B + k * nj

    # Inner loop over j (vectorized by 4)
    xorq    %rax, %rax            # j = 0
    movq    %r13, %rcx            # rcx = nj
    subq    $4, %rcx
    jl      .L_j_tail_entry       # nj < 4

.L_j_vec:
    vmovupd (%rdx,%rax), %ymm3    # B[k][j:j+4]
    vfmadd231pd %ymm2, %ymm3, %ymm4  # ymm4 = ymm3 * ymm2 + C[i][j:j+4]
    vmovupd (%rdi,%rax), %ymm4
    vfmadd231pd %ymm2, %ymm3, %ymm4
    vmovupd %ymm4, (%rdi,%rax)
    addq    $32, %rax
    subq    $4, %rcx
    jge     .L_j_vec

.L_j_tail_entry:
    addq    $4, %rcx
    jle     .L_next_k             # no tail
    # Scalar tail
    movq    %rcx, %r11
.L_j_tail:
    vmovsd  (%rdx,%rax), %xmm3
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  (%rdi,%rax), %xmm4
    vfmadd231sd %xmm2, %xmm3, %xmm4
    vmovsd  %xmm4, (%rdi,%rax)
    addq    $8, %rax
    decq    %r11
    jnz     .L_j_tail

.L_next_k:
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
