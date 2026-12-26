.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (B, C, D) after the 6 pushes (48 bytes)
    movq    56(%rsp), %r10        # B
    movq    64(%rsp), %r11        # C
    movq    72(%rsp), %r12        # D

    # Registers at this point:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8  = tmp, r9 = A, r10 = B, r11 = C, r12 = D
    # xmm0 = alpha, xmm1 = beta

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # ------------------------------------------------------------------
    # Save base pointers that we will need later
    movq    %r8, %r13             # r13 = current tmp row (starts at tmp base)
    movq    %r9, %r14             # r14 = current A row (starts at A base)
    # r8 still holds tmp base, r9 still holds A base (we will reuse r9 for nj_vec)
    movq    %rsi, %r9
    andq    $-4, %r9              # r9 = nj_vec = nj & -4 (vector loop limit for j)

    # Zero vector register
    vxorpd  %ymm4, %ymm4, %ymm4   # ymm4 = 0

    # Loop over i (rows of tmp and A)
    xorq    %rbx, %rbx            # i = 0
.L_phase1_i_loop:
    # Zero tmp row i (length nj)
    xorq    %rax, %rax            # j = 0
    testq   %r9, %r9
    jz      .L_phase1_zero_scalar
.L_phase1_zero_vec:
    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .L_phase1_zero_vec
.L_phase1_zero_scalar:
    cmpq    %rsi, %rax
    jge     .L_phase1_zero_done
.L_phase1_zero_scalar_loop:
    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jne     .L_phase1_zero_scalar_loop
.L_phase1_zero_done:

    # Loop over k (columns of A / rows of B)
    xorq    %rbp, %rbp            # k = 0
    movq    %r10, %r15            # r15 = current B row (starts at B base)
.L_phase1_k_loop:
    # Load A[i][k], multiply by alpha, broadcast to ymm2
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2   # xmm2 = alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2     # ymm2 = broadcast(alpha * A[i][k])

    # Vectorized inner product over j
    xorq    %rax, %rax            # j = 0
    testq   %r9, %r9
    jz      .L_phase1_k_scalar
.L_phase1_k_vec:
    vmovupd (%r15,%rax,8), %ymm5      # load B[k][j:j+3]
    vmulpd  %ymm2, %ymm5, %ymm5       # ymm5 *= ymm2
    vaddpd  (%r13,%rax,8), %ymm5, %ymm5 # ymm5 += tmp[i][j:j+3]
    vmovupd %ymm5, (%r13,%rax,8)      # store back
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .L_phase1_k_vec
.L_phase1_k_scalar:
    cmpq    %rsi, %rax
    jge     .L_phase1_k_scalar_done
.L_phase1_k_scalar_loop:
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  (%r13,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jne     .L_phase1_k_scalar_loop
.L_phase1_k_scalar_done:

    # Advance to next B row
    leaq    (%r15,%rsi,8), %r15   # r15 += 8*nj
    incq    %rbp
    cmpq    %rdx, %rbp
    jne     .L_phase1_k_loop

    # Advance to next tmp row and next A row
    leaq    (%r13,%rsi,8), %r13   # r13 += 8*nj
    leaq    (%r14,%rdx,8), %r14   # r14 += 8*nk
    incq    %rbx
    cmpq    %rdi, %rbx
    jne     .L_phase1_i_loop

    # ------------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # ------------------------------------------------------------------
    # Reset tmp row pointer to base (saved in r8)
    movq    %r8, %r13             # r13 = tmp base
    # Set D row pointer to base (saved in r12)
    movq    %r12, %r14            # r14 = current D row
    # Compute nl_vec
    movq    %rcx, %r9
    andq    $-4, %r9              # r9 = nl_vec = nl & -4
    # Broadcast beta to ymm3
    vbroadcastsd %xmm1, %ymm3     # ymm3 = broadcast(beta)

    # Loop over i (rows of D and tmp)
    xorq    %rbx, %rbx            # i = 0
.L_phase2_i_loop:
    # Scale D row i by beta
    xorq    %rax, %rax            # l = 0
    testq   %r9, %r9
    jz      .L_phase2_scale_scalar
.L_phase2_scale_vec:
    vmovupd (%r14,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .L_phase2_scale_vec
.L_phase2_scale_scalar:
    cmpq    %rcx, %rax
    jge     .L_phase2_scale_done
.L_phase2_scale_scalar_loop:
    vmovsd  (%r14,%rax,8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jne     .L_phase2_scale_scalar_loop
.L_phase2_scale_done:

    # Loop over j (columns of tmp / rows of C)
    xorq    %rbp, %rbp            # j = 0
    movq    %r11, %r15            # r15 = current C row (starts at C base)
.L_phase2_j_loop:
    # Broadcast tmp[i][j] to ymm2
    vmovsd  (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vectorized multiply-add over l
    xorq    %rax, %rax            # l = 0
    testq   %r9, %r9
    jz      .L_phase2_j_scalar
.L_phase2_j_vec:
    vmovupd (%r15,%rax,8), %ymm5      # load C[j][l:l+3]
    vmulpd  %ymm2, %ymm5, %ymm5       # ymm5 *= tmp[i][j]
    vaddpd  (%r14,%rax,8), %ymm5, %ymm5 # ymm5 += D[i][l:l+3]
    vmovupd %ymm5, (%r14,%rax,8)      # store back
    addq    $4, %rax
    cmpq    %r9, %rax
    jne     .L_phase2_j_vec
.L_phase2_j_scalar:
    cmpq    %rcx, %rax
    jge     .L_phase2_j_scalar_done
.L_phase2_j_scalar_loop:
    vmovsd  (%r15,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  (%r14,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r14,%rax,8)
    incq    %rax
    cmpq    %rcx, %rax
    jne     .L_phase2_j_scalar_loop
.L_phase2_j_scalar_done:

    # Advance to next C row
    leaq    (%r15,%rcx,8), %r15   # r15 += 8*nl
    incq    %rbp
    cmpq    %rsi, %rbp
    jne     .L_phase2_j_loop

    # Advance to next tmp row and next D row
    leaq    (%r13,%rsi,8), %r13   # r13 += 8*nj
    leaq    (%r14,%rcx,8), %r14   # r14 += 8*nl
    incq    %rbx
    cmpq    %rdi, %rbx
    jne     .L_phase2_i_loop

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2
