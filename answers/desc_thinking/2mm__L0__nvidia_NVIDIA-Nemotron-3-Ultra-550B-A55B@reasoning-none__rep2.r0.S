.section .text
.global mm2
.type mm2, @function
mm2:
    # Arguments: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=alpha, r9=beta, [rsp+8]=tmp, [rsp+16]=A, [rsp+24]=B, [rsp+32]=C, [rsp+40]=D
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    movq %rdi, %r15   # ni
    movq %rsi, %r14   # nj
    movq %rdx, %r13   # nk
    movq %rcx, %r12   # nl
    movsd %xmm0, %xmm13  # alpha
    movsd %xmm1, %xmm14  # beta
    movq 48(%rsp), %r11  # tmp
    movq 56(%rsp), %r10  # A
    movq 64(%rsp), %r9   # B
    movq 72(%rsp), %r8   # C
    movq 80(%rsp), %rbp  # D

    # Broadcast alpha and beta to YMM registers
    vmovsd %xmm13, %xmm15
    vbroadcastsd %xmm15, %ymm15
    vmovsd %xmm14, %xmm12
    vbroadcastsd %xmm12, %ymm12

    # ============================================================
    # Phase 1: tmp = alpha * A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # ============================================================
    xorq %rax, %rax         # i = 0
.loop_i_phase1:
    xorq %rbx, %rbx         # j = 0
.loop_j_phase1:
    vxorpd %ymm0, %ymm0, %ymm0    # sum = 0
    xorq %rcx, %rcx         # k = 0
.loop_k_phase1:
    # Load A[i*nk + k]
    movq %rax, %rdi
    imulq %r13, %rdi        # i * nk
    addq %rcx, %rdi         # + k
    vmovsd (%r10,%rdi,8), %xmm1   # A_ik

    # Load B[k*nj + j]
    movq %rcx, %rdi
    imulq %r14, %rdi        # k * nj
    addq %rbx, %rdi         # + j
    vmovsd (%r9,%rdi,8), %xmm2    # B_kj

    # Multiply and accumulate: sum += alpha * A_ik * B_kj
    vmulsd %xmm1, %xmm2, %xmm1
    vmulsd %xmm13, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rcx
    cmpq %r13, %rcx
    jl .loop_k_phase1

    # Store tmp[i*nj + j]
    movq %rax, %rdi
    imulq %r14, %rdi        # i * nj
    addq %rbx, %rdi         # + j
    vmovsd %xmm0, (%r11,%rdi,8)

    incq %rbx
    cmpq %r14, %rbx
    jl .loop_j_phase1

    incq %rax
    cmpq %r15, %rax
    jl .loop_i_phase1

    # ============================================================
    # Phase 2: D = beta * D + tmp * C
    # D is ni x nl (in/out), tmp is ni x nj, C is nj x nl
    # ============================================================
    xorq %rax, %rax         # i = 0
.loop_i_phase2:
    xorq %rbx, %rbx         # j = 0
.loop_j_phase2:
    # Load D[i*nl + j]
    movq %rax, %rcx
    imulq %r12, %rcx        # i * nl
    addq %rbx, %rcx         # + j
    vmovsd (%rbp,%rcx,8), %xmm0   # D_ij
    vmulsd %xmm14, %xmm0, %xmm0   # beta * D_ij

    xorq %rdx, %rdx         # k = 0
.loop_k_phase2:
    # Load tmp[i*nj + k]
    movq %rax, %rdi
    imulq %r14, %rdi        # i * nj
    addq %rdx, %rdi         # + k
    vmovsd (%r11,%rdi,8), %xmm1   # tmp_ik

    # Load C[k*nl + j]
    movq %rdx, %rdi
    imulq %r12, %rdi        # k * nl
    addq %rbx, %rdi         # + j
    vmovsd (%r8,%rdi,8), %xmm2    # C_kj

    # Multiply and accumulate: D_ij += tmp_ik * C_kj
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0

    incq %rdx
    cmpq %r14, %rdx
    jl .loop_k_phase2

    # Store D[i*nl + j]
    vmovsd %xmm0, (%rbp,%rcx,8)

    incq %rbx
    cmpq %r12, %rbx
    jl .loop_j_phase2

    incq %rax
    cmpq %r15, %rax
    jl .loop_i_phase2

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
