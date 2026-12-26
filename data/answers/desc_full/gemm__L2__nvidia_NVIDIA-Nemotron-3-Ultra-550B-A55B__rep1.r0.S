.section .text
.globl gemm
.type gemm, @function
gemm:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument mapping (System V AMD64 ABI):
    # rdi = ni, rsi = nj, rdx = nk
    # xmm0 = alpha, xmm1 = beta
    # rcx = C, r8 = A, r9 = B

    # Copy loop bounds to callee-saved registers
    movq    %rdi, %r15          # r15 = ni
    movq    %rsi, %r14          # r14 = nj
    movq    %rdx, %r13          # r13 = nk

    # Broadcast alpha and beta to YMM registers for vector ops
    vbroadcastsd  %xmm0, %ymm0  # ymm0 = valpha
    vbroadcastsd  %xmm1, %ymm1  # ymm1 = vbeta

    # Outer loop over i (rows of A and C)
    xorq    %r12, %r12          # r12 = i = 0
.loop_i:
    cmpq    %r15, %r12
    jge     .end_i

    # Compute base pointer for row i of C: C_row = C + i * nj * 8
    movq    %r12, %rax
    imulq   %r14, %rax          # rax = i * nj
    leaq    (%rcx,%rax,8), %rbp # rbp = C_row

    # Compute base pointer for row i of A: A_row = A + i * nk * 8
    movq    %r12, %rax
    imulq   %r13, %rax          # rax = i * nk
    leaq    (%r8,%rax,8), %rbx  # rbx = A_row

    # ---------------------------------------------------------
    # First, scale row i of C by beta (C = beta * C)
    # ---------------------------------------------------------
    xorq    %rsi, %rsi          # rsi = j = 0
.scale_vec:
    leaq    4(%rsi), %rax
    cmpq    %r14, %rax
    jg      .scale_scalar

    vmovupd (%rbp,%rsi,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4     # ymm4 = beta * C
    vmovupd %ymm4, (%rbp,%rsi,8)
    addq    $4, %rsi
    jmp     .scale_vec

.scale_scalar:
    cmpq    %r14, %rsi
    jge     .scale_done
    vmovsd  (%rbp,%rsi,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4     # xmm4 = beta * C
    vmovsd  %xmm4, (%rbp,%rsi,8)
    addq    $1, %rsi
    jmp     .scale_scalar

.scale_done:

    # ---------------------------------------------------------
    # Loop over k (columns of A / rows of B)
    # ---------------------------------------------------------
    xorq    %rdi, %rdi          # rdi = k = 0
.loop_k:
    cmpq    %r13, %rdi
    jge     .end_k

    # Load A[i,k] and broadcast to YMM
    vmovsd  (%rbx,%rdi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2       # ymm2 = [a_ik, a_ik, a_ik, a_ik]
    vmulpd  %ymm0, %ymm2, %ymm5     # ymm5 = alpha * a_ik (vector)

    # Compute base pointer for row k of B: B_row = B + k * nj * 8
    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%r9,%rax,8), %r10      # r10 = B_row

    # ---------------------------------------------------------
    # Inner loop over j (columns of B and C) - accumulate alpha*A*B
    # ---------------------------------------------------------
    xorq    %rsi, %rsi          # rsi = j = 0
.acc_vec:
    leaq    4(%rsi), %rax
    cmpq    %r14, %rax
    jg      .acc_scalar

    vmovupd (%rbp,%rsi,8), %ymm4      # load C
    vmovupd (%r10,%rsi,8), %ymm3      # load B
    vmulpd  %ymm5, %ymm3, %ymm3       # ymm3 = alpha*a_ik * B
    vaddpd  %ymm3, %ymm4, %ymm4       # C += alpha*a_ik*B
    vmovupd %ymm4, (%rbp,%rsi,8)      # store C
    addq    $4, %rsi
    jmp     .acc_vec

.acc_scalar:
    cmpq    %r14, %rsi
    jge     .acc_done
    vmovsd  (%rbp,%rsi,8), %xmm4      # load C
    vmovsd  (%r10,%rsi,8), %xmm3      # load B
    vmulsd  %xmm5, %xmm3, %xmm3       # xmm3 = alpha*a_ik * B (xmm5 is low 64 bits of ymm5)
    vaddsd  %xmm3, %xmm4, %xmm4       # C += ...
    vmovsd  %xmm4, (%rbp,%rsi,8)      # store C
    addq    $1, %rsi
    jmp     .acc_scalar

.acc_done:
    addq    $1, %rdi
    jmp     .loop_k

.end_k:
    addq    $1, %r12
    jmp     .loop_i

.end_i:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemm, .-gemm
