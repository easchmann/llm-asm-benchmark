.section .text
.globl mm3
.type mm3, @function
mm3:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Arguments (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # R8  = nm, R9  = E
    # [RSP+48] = A, [RSP+56] = B, [RSP+64] = F, [RSP+72] = C, [RSP+80] = D, [RSP+88] = G

    movq %rdi, %r12    # ni
    movq %rsi, %r13    # nj
    movq %rdx, %r14    # nk
    movq %rcx, %r15    # nl
    movq %r8, %rbx     # nm
    movq %r9, %r9      # E (keep in r9)

    movq 48(%rsp), %r10  # A
    movq 56(%rsp), %r11  # B
    movq 64(%rsp), %rax  # F
    movq 72(%rsp), %rcx  # C
    movq 80(%rsp), %rdx  # D
    movq 88(%rsp), %r8   # G

    # We will compute E = A * B (ni x nj), F = C * D (nj x nl), then G = E * F (ni x nl)
    # Use block matrix multiplication with AVX2 (256-bit YMM registers, 4 doubles per vector)

    # -------------------------
    # Phase 1: Compute E = A * B
    # E (ni x nj), A (ni x nk), B (nk x nj)
    # -------------------------
    xorq %rdi, %rdi        # i = 0
.L_outer_i_E:
    cmpq %r12, %rdi
    jge .L_done_E

    xorq %rsi, %rsi        # j = 0
.L_outer_j_E:
    cmpq %r13, %rsi
    jge .L_next_i_E

    # Initialize accumulator for E[i,j] to 0
    vxorpd %ymm0, %ymm0, %ymm0   # accumulator (4 doubles)
    vxorpd %ymm1, %ymm1, %ymm1   # accumulator (4 doubles)
    vxorpd %ymm2, %ymm2, %ymm2   # accumulator (4 doubles)
    vxorpd %ymm3, %ymm3, %ymm3   # accumulator (4 doubles)
    # We'll accumulate in 4 ymm registers to reduce dependency chain, then sum at end

    xorq %rcx, %rcx        # k = 0
.L_inner_k_E:
    cmpq %r14, %rcx
    jge .L_end_k_E

    # Load A[i, k] (broadcast to 4 lanes)
    movq %rdi, %rax
    imulq %r14, %rax       # i * nk
    addq %rcx, %rax        # + k
    vmovsd (%r10,%rax,8), %xmm4
    vbroadcastsd %xmm4, %ymm4   # broadcast A[i,k] to all 4 lanes

    # Load B[k, j*4 : j*4+3] (contiguous, 4 doubles)
    movq %rcx, %rax
    imulq %r13, %rax       # k * nj
    addq %rsi, %rax        # + j
    vmovupd (%r11,%rax,8), %ymm5

    # Multiply and accumulate
    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vfmadd231pd %ymm4, %ymm5, %ymm3

    incq %rcx
    jmp .L_inner_k_E

.L_end_k_E:
    # Horizontal sum of 4 accumulators
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # Now ymm0 holds 4 partial sums for E[i, j..j+3]
    # Store to E[i*nj + j]
    movq %rdi, %rax
    imulq %r13, %rax       # i * nj
    addq %rsi, %rax        # + j
    vmovupd %ymm0, (%r9,%rax,8)

    addq $4, %rsi
    jmp .L_outer_j_E

.L_next_i_E:
    incq %rdi
    jmp .L_outer_i_E

.L_done_E:

    # -------------------------
    # Phase 2: Compute F = C * D
    # F (nj x nl), C (nj x nm), D (nm x nl)
    # -------------------------
    xorq %rdi, %rdi        # i = 0 (row of C, row of F)
.L_outer_i_F:
    cmpq %r13, %rdi
    jge .L_done_F

    xorq %rsi, %rsi        # j = 0 (col of D, col of F)
.L_outer_j_F:
    cmpq %r15, %rsi
    jge .L_next_i_F

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xorq %rcx, %rcx        # k = 0
.L_inner_k_F:
    cmpq %rbx, %rcx
    jge .L_end_k_F

    # Load C[i, k]
    movq %rdi, %rax
    imulq %rbx, %rax       # i * nm
    addq %rcx, %rax
    vmovsd (%rcx,%rax,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Load D[k, j*4 : j*4+3]
    movq %rcx, %rax
    imulq %r15, %rax       # k * nl
    addq %rsi, %rax
    vmovupd (%rdx,%rax,8), %ymm5

    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vfmadd231pd %ymm4, %ymm5, %ymm3

    incq %rcx
    jmp .L_inner_k_F

.L_end_k_F:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # Store to F[i*nl + j]
    movq %rdi, %rax
    imulq %r15, %rax
    addq %rsi, %rax
    vmovupd %ymm0, (%rax,%rax,8)  # Wait: F base is in %rax? Actually F base is in %rax from earlier? We saved F in %rax at start but then overwrote. Let's fix.

    # We need F base address. We stored it in %rax at beginning but then used %rax for indexing.
    # Let's reload F base from stack: 64(%rsp)
    movq 64(%rsp), %rax
    movq %rdi, %rcx
    imulq %r15, %rcx
    addq %rsi, %rcx
    vmovupd %ymm0, (%rax,%rcx,8)

    addq $4, %rsi
    jmp .L_outer_j_F

.L_next_i_F:
    incq %rdi
    jmp .L_outer_i_F

.L_done_F:

    # -------------------------
    # Phase 3: Compute G = E * F
    # G (ni x nl), E (ni x nj), F (nj x nl)
    # -------------------------
    xorq %rdi, %rdi        # i = 0
.L_outer_i_G:
    cmpq %r12, %rdi
    jge .L_done_G

    xorq %rsi, %rsi        # j = 0
.L_outer_j_G:
    cmpq %r15, %rsi
    jge .L_next_i_G

    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    xorq %rcx, %rcx        # k = 0
.L_inner_k_G:
    cmpq %r13, %rcx
    jge .L_end_k_G

    # Load E[i, k]
    movq %rdi, %rax
    imulq %r13, %rax
    addq %rcx, %rax
    vmovsd (%r9,%rax,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Load F[k, j*4 : j*4+3]
    # F base is at 64(%rsp)
    movq 64(%rsp), %rax
    movq %rcx, %rdx
    imulq %r15, %rdx
    addq %rsi, %rdx
    vmovupd (%rax,%rdx,8), %ymm5

    vfmadd231pd %ymm4, %ymm5, %ymm0
    vfmadd231pd %ymm4, %ymm5, %ymm1
    vfmadd231pd %ymm4, %ymm5, %ymm2
    vfmadd231pd %ymm4, %ymm5, %ymm3

    incq %rcx
    jmp .L_inner_k_G

.L_end_k_G:
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    # Store to G[i*nl + j]
    movq %r8, %rax         # G base
    movq %rdi, %rcx
    imulq %r15, %rcx
    addq %rsi, %rcx
    vmovupd %ymm0, (%rax,%rcx,8)

    addq $4, %rsi
    jmp .L_outer_j_G

.L_next_i_G:
    incq %rdi
    jmp .L_outer_i_G

.L_done_G:

    # Cleanup
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
