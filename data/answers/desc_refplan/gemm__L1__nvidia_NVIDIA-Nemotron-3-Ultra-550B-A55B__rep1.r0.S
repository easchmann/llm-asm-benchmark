#include <sys/asm.h>

.text
.globl gemm
.type gemm, @function
.align 16
gemm:
    # Save callee-saved register
    pushq   %rbx

    # rbx = nj & -4 (end of vectorizable part over columns)
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # Broadcast beta to ymm5 (four lanes)
    vbroadcastsd %xmm1, %ymm5

    # rdi = ni (row counter)
    testq   %rdi, %rdi
    jz      .L_end

.L_row_loop:
    # ---- Scale current row of C by beta ----
    # Vector part: j = 0 .. rbx-1 step 4
    xorq    %rax, %rax
    testq   %rbx, %rbx
    jz      .L_scalar_beta
.L_vector_beta:
    vmovupd (%rcx,%rax,8), %ymm3
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .L_vector_beta

    # Scalar part: j = rbx .. nj-1
.L_scalar_beta:
    cmpq    %rsi, %rax
    jge     .L_beta_done
.L_scalar_beta_loop:
    vmovsd  (%rcx,%rax,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_scalar_beta_loop

.L_beta_done:
    # ---- Loop over k (0 .. nk-1) ----
    movq    %r9, %r10          # r10 = current row of B (starts at B)
    xorq    %r11, %r11         # k = 0
    testq   %rdx, %rdx
    jz      .L_k_done          # nk >= 1 per problem, but be safe

.L_k_loop:
    # s = alpha * A[i][k]
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2  # ymm2 = broadcast(s)

    # Vector part over columns
    xorq    %rax, %rax
    testq   %rbx, %rbx
    jz      .L_scalar_k
.L_vector_k:
    vmovupd (%r10,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%rcx,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jl      .L_vector_k

    # Scalar part over columns
.L_scalar_k:
    cmpq    %rsi, %rax
    jge     .L_scalar_k_done
.L_scalar_k_loop:
    vmovsd  (%r10,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rcx,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jl      .L_scalar_k_loop

.L_scalar_k_done:
    # Advance to next row of B: r10 += 8 * nj
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jl      .L_k_loop

.L_k_done:
    # Advance to next row of C and A
    leaq    (%rcx,%rsi,8), %rcx   # C row += 8 * nj
    leaq    (%r8,%rdx,8), %r8     # A row += 8 * nk
    decq    %rdi
    jnz     .L_row_loop

.L_end:
    vzeroupper
    popq    %rbx
    ret

.size gemm, .-gemm
