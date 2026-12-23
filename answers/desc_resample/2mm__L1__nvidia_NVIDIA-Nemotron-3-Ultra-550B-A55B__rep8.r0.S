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

    # Save arguments into registers
    # Integer/pointer args: ni(RDI), nj(RSI), nk(RDX), nl(RCX), tmp(R8), A(R9), B(stack), C(stack), D(stack)
    # FP args: alpha(XMM0), beta(XMM1)
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %rbx          # tmp base
    movq    %r9,  %rbp          # A base
    movq    56(%rsp), %r10      # B base (stack offset after 6 pushes)
    movq    64(%rsp), %r11      # C base
    movq    72(%rsp), %r9       # D base

    # Preserve alpha and beta in XMM4/XMM5
    vmovapd %xmm0, %xmm4        # alpha
    vmovapd %xmm1, %xmm5        # beta

    # ------------------------------------------------------------
    # First kernel: tmp = alpha * A * B
    # A: ni x nk, B: nk x nj, tmp: ni x nj
    # ------------------------------------------------------------
    # Broadcast alpha to YMM3
    vbroadcastsd %xmm4, %ymm3   # ymm3 = alpha

    # Initialize row pointers
    movq    %rbx, %rsi          # tmp_row_ptr = tmp
    movq    %rbp, %rdi          # A_row_ptr = A

    xorq    %rax, %rax          # i = 0
.L_i_loop:
    cmpq    %r12, %rax
    jge     .L_i_loop_end

    xorq    %rcx, %rcx          # j_chunk = 0
.L_j_chunk_loop:
    cmpq    %r13, %rcx
    jge     .L_j_chunk_loop_end

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    xorq    %rdx, %rdx          # k = 0
    movq    %r10, %r11          # B_row_ptr = B base (r11 used as B_row_ptr)
.L_k_loop:
    cmpq    %r14, %rdx
    jge     .L_k_loop_end

    # Load A[i][k] and broadcast
    vmovsd  (%rdi,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load B[k][j_chunk:j_chunk+4]
    vmovupd (%r11,%rcx,8), %ymm2

    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    # B_row_ptr += nj*8
    leaq    (%r11,%r13,8), %r11
    jmp     .L_k_loop
.L_k_loop_end:

    # Scale by alpha
    vmulpd  %ymm3, %ymm0, %ymm0

    # Store to tmp
    vmovupd %ymm0, (%rsi,%rcx,8)

    addq    $4, %rcx
    jmp     .L_j_chunk_loop
.L_j_chunk_loop_end:

    # Scalar remainder for j (nj % 4)
    movq    %r13, %rcx
    andq    $-4, %rcx           # rcx = nj & ~3
.L_j_scalar_loop:
    cmpq    %r13, %rcx
    jge     .L_j_scalar_end

    vxorpd  %xmm0, %xmm0, %xmm0 # scalar accumulator
    xorq    %rdx, %rdx
    movq    %r10, %r11          # B_row_ptr = B base
.L_k_scalar_loop:
    cmpq    %r14, %rdx
    jge     .L_k_scalar_end

    vmovsd  (%rdi,%rdx,8), %xmm1
    vmovsd  (%r11,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    leaq    (%r11,%r13,8), %r11
    jmp     .L_k_scalar_loop
.L_k_scalar_end:

    vmulsd  %xmm4, %xmm0, %xmm0 # multiply by alpha (xmm4)
    vmovsd  %xmm0, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .L_j_scalar_loop
.L_j_scalar_end:

    # Advance row pointers for next i
    leaq    (%rsi,%r13,8), %rsi # tmp_row_ptr += nj*8
    leaq    (%rdi,%r14,8), %rdi # A_row_ptr += nk*8
    incq    %rax
    jmp     .L_i_loop
.L_i_loop_end:

    # ------------------------------------------------------------
    # Second kernel: D = beta * D + tmp * C
    # tmp: ni x nj, C: nj x nl, D: ni x nl
    # ------------------------------------------------------------
    # Reload C base (was overwritten in first kernel)
    movq    64(%rsp), %r11      # C base

    # Broadcast beta to YMM2
    vbroadcastsd %xmm5, %ymm2   # ymm2 = beta

    # Initialize row pointers
    movq    %rbx, %rsi          # tmp_row_ptr = tmp
    movq    %r9,  %rdi          # D_row_ptr = D

    xorq    %rax, %rax          # i = 0
.L2_i_loop:
    cmpq    %r12, %rax
    jge     .L2_i_loop_end

    xorq    %rcx, %rcx          # j_chunk = 0
.L2_j_chunk_loop:
    cmpq    %r15, %rcx
    jge     .L2_j_chunk_loop_end

    # Load D[i][j_chunk:j_chunk+4] and scale by beta
    vmovupd (%rdi,%rcx,8), %ymm0
    vmulpd  %ymm2, %ymm0, %ymm0

    xorq    %rdx, %rdx          # k = 0
    movq    %r11, %r10          # C_row_ptr = C base (r10 used as C_row_ptr)
.L2_k_loop:
    cmpq    %r13, %rdx
    jge     .L2_k_loop_end

    # Load tmp[i][k] and broadcast
    vmovsd  (%rsi,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Load C[k][j_chunk:j_chunk+4]
    vmovupd (%r10,%rcx,8), %ymm2

    # Multiply and accumulate
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    incq    %rdx
    # C_row_ptr += nl*8
    leaq    (%r10,%r15,8), %r10
    jmp     .L2_k_loop
.L2_k_loop_end:

    # Store result to D
    vmovupd %ymm0, (%rdi,%rcx,8)

    addq    $4, %rcx
    jmp     .L2_j_chunk_loop
.L2_j_chunk_loop_end:

    # Scalar remainder for j (nl % 4)
    movq    %r15, %rcx
    andq    $-4, %rcx           # rcx = nl & ~3
.L2_j_scalar_loop:
    cmpq    %r15, %rcx
    jge     .L2_j_scalar_end

    # Load D[i][j] and scale by beta
    vmovsd  (%rdi,%rcx,8), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0 # beta in xmm5

    xorq    %rdx, %rdx
    movq    %r11, %r10          # C_row_ptr = C base
.L2_k_scalar_loop:
    cmpq    %r13, %rdx
    jge     .L2_k_scalar_end

    vmovsd  (%rsi,%rdx,8), %xmm1
    vmovsd  (%r10,%rcx,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    incq    %rdx
    leaq    (%r10,%r15,8), %r10
    jmp     .L2_k_scalar_loop
.L2_k_scalar_end:

    vmovsd  %xmm0, (%rdi,%rcx,8)

    incq    %rcx
    jmp     .L2_j_scalar_loop
.L2_j_scalar_end:

    # Advance row pointers for next i
    leaq    (%rsi,%r13,8), %rsi # tmp_row_ptr += nj*8
    leaq    (%rdi,%r15,8), %rdi # D_row_ptr += nl*8
    incq    %rax
    jmp     .L2_i_loop
.L2_i_loop_end:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
