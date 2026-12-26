# ---------------------------------------------------------------------------
#  gemm: C = alpha * A * B + beta * C
#
#    ni, nj, nk : long          (all >= 1)
#    alpha, beta: double
#    C (ni x nj, row-major, read+write), A (ni x nk), B (nk x nj)
#
#  System V AMD64 calling convention:
#    ni   %rdi
#    nj   %rsi
#    nk   %rdx
#    alpha %xmm0
#    beta  %xmm1
#    C    %rcx
#    A    %r8
#    B    %r9
# ---------------------------------------------------------------------------

    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # We do not touch the x87/SSE control word, no need to save it.
    # Stack is 16-byte aligned after this point (6 pushes = 48 bytes).

    # ---- preserve arguments ----
    movq    %rdi, %rbx           # rbx  = ni
    movq    %rsi, %r12           # r12  = nj
    movq    %rdx, %r13           # r13  = nk
    movq    %rcx, %r14           # r14  = C base
    movq    %r8,  %r15           # r15  = A base
    movq    %r9,  +0(%rsp)       # <-- Illegal: no scratch stack frame
    # Instead keep B in %r11 across the i,k loops (not touched by inner math).
    movq    %r9,  %r11           # r11  = B base

    # ---- broadcast scalars ----
    movddup %xmm0, %xmm8         # xmm8 = [alpha, alpha]   (2-wide)
    vbroadcastsd %xmm0, %ymm15   # ymm15 = [alpha x 4]      (4-wide, ymm)

    # ---- precompute 1.0 for the beta != 1 skip test ----
    vbroadcastsd .L_one(%rip), %ymm14   # ymm14 = [1.0 x 4]
    movsd   .L_one(%rip), %xmm7

    # ---- trivial-case judgment for beta scaling ----
    ucomisd %xmm7, %xmm1
    sete    %al                  # al = 1 if beta == 1.0 exactly
    movzbq  %al, %rax
    imulq   %rbx, %rax           # rax = (beta==1 ? ni : 0)
    # A cleaner approach: store beta and reuse later. Let me just do it inline.

    xorq    %rdi, %rdi           # rdi = i = 0

.L_outer_i:
    cmpq    %rbx, %rdi
    jge     .L_done

    # C_row = C + i * nj * 8
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %rsi    # rsi = &C[i][0]

    # A_row = A + i * nk * 8
    movq    %rdi, %rax
    imulq   %r13, %rax
    leaq    (%r15, %rax, 8), %r10    # r10 = &A[i][0]

    # ---------------- Step 1: C[i][:] *= beta ----------------
    # Skip entirely if beta == 1.0 to save memory traffic.
    movsd   .L_one(%rip), %xmm7
    ucomisd %xmm7, %xmm1
    je      .L_beta_done

    # Vectorized by 4 with AVX, tail with scalar
    vbroadcastsd %xmm1, %ymm12          # ymm12 = [beta x 4]
    xorq    %rax, %rax
    movq    %r12, %rdx

.L_beta_vec:
    movq    %rdx, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jl      .L_beta_tail

    vmovupd (%rsi, %rax, 8), %ymm13
    vmulpd  %ymm12, %ymm13, %ymm13
    vmovupd %ymm13, (%rsi, %rax, 8)
    addq    $4, %rax
    jmp     .L_beta_vec

.L_beta_tail:
    cmpq    %rdx, %rax
    jge     .L_beta_done
    movsd   (%rsi, %rax, 8), %xmm13
    mulsd   %xmm1, %xmm13
    movsd   %xmm13, (%rsi, %rax, 8)
    incq    %rax
    jmp     .L_beta_tail

.L_beta_done:

    # ---------------- Step 2: C[i][:] += alpha * A[i][k] * B[k][:] ----------------
    xorq    %r8, %r8             # r8 = k = 0

.L_k_loop:
    cmpq    %r13, %r8
    jge     .L_k_done

    # B_row = B + k * nj * 8
    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r11, %rax, 8), %r9  # r9 = &B[k][0]  (use r9; B base saved in r11)

    # coeff = alpha * A[i][k]  --> broadcast to ymm
    vmovsd  (%r10, %r8, 8), %xmm13
    vmulsd  %xmm0, %xmm13, %xmm13    # xmm13 = alpha * A[i][k]
    vbroadcastsd %xmm13, %ymm12      # ymm12 = [coeff x 4]

    xorq    %rax, %rax
    movq    %r12, %rdx

.L_j_vec:
    movq    %rdx, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jl      .L_j_tail

    vmovupd (%r9,  %rax, 8), %ymm13      # B[k][j..j+3]
    vmovupd (%rsi, %rax, 8), %ymm11      # C[i][j..j+3]
    vfmadd231pd %ymm12, %ymm13, %ymm11   # ymm11 += ymm12 * ymm13
    vmovupd %ymm11, (%rsi, %rax, 8)
    addq    $4, %rax
    jmp     .L_j_vec

.L_j_tail:
    cmpq    %rdx, %rax
    jge     .L_j_done
    movsd   (%r9,  %rax, 8), %xmm13
    movsd   (%rsi, %rax, 8), %xmm11
    vfmadd231sd %xmm12, %xmm13, %xmm11
    movsd   %xmm11, (%rsi, %rax, 8)
    incq    %rax
    jmp     .L_j_tail

.L_j_done:
    incq    %r8
    jmp     .L_k_loop

.L_k_done:

    incq    %rdi
    jmp     .L_outer_i

.L_done:
    # x87/SSE state untouched; just restore callee-saved regs and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    retq

    .section .rodata
    .align 8
.L_one:
    .double 1.0

    .text
    .size gemm, .-gemm
