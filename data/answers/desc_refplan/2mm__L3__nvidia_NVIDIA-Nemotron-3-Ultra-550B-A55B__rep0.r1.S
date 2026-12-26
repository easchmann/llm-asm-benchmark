.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments: B, C, D (after 6 pushes, they are at 56, 64, 72)
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Register arguments:
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = tmp, r9 = A
    # xmm0 = alpha, xmm1 = beta

    # Broadcast beta to ymm3 for phase 2
    vbroadcastsd %xmm1, %ymm3

    # ============================================================
    # Phase 1: tmp = alpha * A * B
    # ============================================================
    # Initialize row pointers for i = 0
    movq %r8, %r13        # tmp_row = tmp
    movq %r9, %r14        # A_row = A
    # Compute nj_vec = nj & -4 (multiple of 4)
    movq %rsi, %r9
    andq $-4, %r9         # r9 = nj_vec
    # Zero register for initialization
    vxorpd %ymm4, %ymm4, %ymm4

    xorq %rbx, %rbx       # i = 0
.L_i_loop_phase1:
    # Zero tmp row (r13) for nj elements
    testq %r9, %r9
    jz .L_scalar_zero_phase1
    xorq %rax, %rax       # j = 0
.L_vec_zero_phase1:
    vmovupd %ymm4, (%r13, %rax, 8)
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_vec_zero_phase1
.L_scalar_zero_phase1:
    movq %r9, %rax        # j = nj_vec
.L_scalar_zero_loop_phase1:
    cmpq %rsi, %rax
    jge .L_zero_done_phase1
    vmovsd %xmm4, (%r13, %rax, 8)
    incq %rax
    jmp .L_scalar_zero_loop_phase1
.L_zero_done_phase1:

    # Loop over k (0 .. nk-1)
    xorq %rbp, %rbp       # k = 0
    movq %r10, %r15       # B_row = B (k=0)
.L_k_loop_phase1:
    # Load A[i][k], multiply by alpha, broadcast
    vmovsd (%r14, %rbp, 8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vectorized j loop
    testq %r9, %r9
    jz .L_scalar_j_loop_phase1
    xorq %rax, %rax       # j = 0
.L_vec_j_loop_phase1:
    vmovupd (%r15, %rax, 8), %ymm5      # load B[k][j..j+3]
    vmulpd %ymm2, %ymm5, %ymm5          # multiply by s
    vmovupd (%r13, %rax, 8), %ymm4      # load tmp[i][j..j+3]
    vaddpd %ymm5, %ymm4, %ymm4          # accumulate
    vmovupd %ymm4, (%r13, %rax, 8)      # store back
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_vec_j_loop_phase1

.L_scalar_j_loop_phase1:
    movq %r9, %rax
.L_scalar_j_loop_body_phase1:
    cmpq %rsi, %rax
    jge .L_j_loop_done_phase1
    vmovsd (%r15, %rax, 8), %xmm5
    vmulsd %xmm2, %xmm5, %xmm5
    vmovsd (%r13, %rax, 8), %xmm4
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%r13, %rax, 8)
    incq %rax
    jmp .L_scalar_j_loop_body_phase1
.L_j_loop_done_phase1:

    # Next k
    incq %rbp
    leaq (,%rsi,8), %rax   # stride = 8*nj
    addq %rax, %r15        # advance B_row
    cmpq %rdx, %rbp
    jl .L_k_loop_phase1

    # Next i
    incq %rbx
    leaq (,%rsi,8), %rax
    addq %rax, %r13        # advance tmp_row by 8*nj
    leaq (,%rdx,8), %rax
    addq %rax, %r14        # advance A_row by 8*nk
    cmpq %rdi, %rbx
    jl .L_i_loop_phase1

    # ============================================================
    # Phase 2: D = beta * D + tmp * C
    # ============================================================
    # Compute nl_vec = nl & -4
    movq %rcx, %r9
    andq $-4, %r9         # r9 = nl_vec

    # Initialize row pointers for i = 0
    movq %r8, %r13        # tmp_row = tmp
    movq %r12, %r14       # D_row = D

    xorq %rbx, %rbx       # i = 0
.L_i_loop_phase2:
    # Scale D_row by beta
    testq %r9, %r9
    jz .L_scalar_scale_phase2
    xorq %rax, %rax
.L_vec_scale_phase2:
    vmovupd (%r14, %rax, 8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %rax, 8)
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_vec_scale_phase2
.L_scalar_scale_phase2:
    movq %r9, %rax
.L_scalar_scale_loop_phase2:
    cmpq %rcx, %rax
    jge .L_scale_done_phase2
    vmovsd (%r14, %rax, 8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14, %rax, 8)
    incq %rax
    jmp .L_scalar_scale_loop_phase2
.L_scale_done_phase2:

    # Loop over j (0 .. nj-1)
    xorq %rbp, %rbp       # j = 0
    movq %r11, %r15       # C_row = C (j=0)
.L_j_loop_phase2:
    # Load tmp[i][j], broadcast
    vmovsd (%r13, %rbp, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vectorized l loop
    testq %r9, %r9
    jz .L_scalar_l_loop_phase2
    xorq %rax, %rax
.L_vec_l_loop_phase2:
    vmovupd (%r15, %rax, 8), %ymm4      # load C[j][l..l+3]
    vmulpd %ymm2, %ymm4, %ymm4          # multiply by t
    vmovupd (%r14, %rax, 8), %ymm5      # load D[i][l..l+3]
    vaddpd %ymm4, %ymm5, %ymm5          # accumulate
    vmovupd %ymm5, (%r14, %rax, 8)      # store back
    addq $4, %rax
    cmpq %r9, %rax
    jl .L_vec_l_loop_phase2

.L_scalar_l_loop_phase2:
    movq %r9, %rax
.L_scalar_l_loop_body_phase2:
    cmpq %rcx, %rax
    jge .L_l_loop_done_phase2
    vmovsd (%r15, %rax, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vmovsd (%r14, %rax, 8), %xmm5
    vaddsd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%r14, %rax, 8)
    incq %rax
    jmp .L_scalar_l_loop_body_phase2
.L_l_loop_done_phase2:

    # Next j
    incq %rbp
    leaq (,%rcx,8), %rax   # stride = 8*nl
    addq %rax, %r15        # advance C_row
    cmpq %rsi, %rbp
    jl .L_j_loop_phase2

    # Next i
    incq %rbx
    leaq (,%rsi,8), %rax
    addq %rax, %r13        # advance tmp_row by 8*nj
    leaq (,%rcx,8), %rax
    addq %rax, %r14        # advance D_row by 8*nl
    cmpq %rdi, %rbx
    jl .L_i_loop_phase2

    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
