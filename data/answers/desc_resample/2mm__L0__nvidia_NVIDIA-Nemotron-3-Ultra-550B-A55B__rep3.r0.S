.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load arguments from registers and stack
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # XMM0 = alpha, XMM1 = beta
    # R8  = tmp, R9 = A
    # Stack: [RSP+48] = B, [RSP+56] = C, [RSP+64] = D (after saving 6 registers, RSP is 8*6=48 lower than entry)
    movq    48(%rsp), %r10    # B
    movq    56(%rsp), %r11    # C
    movq    64(%rsp), %r12    # D

    # Save important arguments in callee-saved registers for later use
    movq    %rdi, %r13        # r13 = ni
    movq    %rsi, %r14        # r14 = nj
    movq    %rdx, %r15        # r15 = nk
    movq    %rcx, %rbp        # rbp = nl
    # r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd    %xmm0, %ymm0      # ymm0 = alpha (4 copies)
    vbroadcastsd    %xmm1, %ymm1      # ymm1 = beta (4 copies)

    # ------------------------------------------------------------
    # Part 1: tmp = alpha * A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # We'll zero tmp first, then do i, k, j loops with vectorization over j.
    # ------------------------------------------------------------

    # Zero tmp (ni * nj elements)
    # We'll use a simple loop: for i in 0..ni-1, for j in 0..nj-1 step 4
    xorq    %rbx, %rbx            # i = 0
.Lzero_i:
    cmpq    %r13, %rbx
    jge     .Lzero_done
    xorq    %rcx, %rcx            # j = 0
    movq    %r8, %rax             # tmp base
    imulq   %r14, %rax            # i * nj
    addq    %rbx, %rax            # wait, we need i*nj, but rbx is i. Actually we want i*nj.
    # Let's compute base address for row i: tmp + i*nj
    movq    %r8, %rax
    imulq   %r14, %rbx            # rbx = i * nj (but we need i for loop counter, so use another reg)
    # Better: keep i in rbx, compute row base in rdx
    movq    %rbx, %rdx
    imulq   %r14, %rdx            # rdx = i * nj
    addq    %r8, %rdx             # rdx = tmp + i*nj
    xorq    %rcx, %rcx            # j = 0
.Lzero_j:
    cmpq    %r14, %rcx
    jge     .Lzero_next_i
    # Check if we can do 4 elements
    leaq    4(%rcx), %rax
    cmpq    %r14, %rax
    jg      .Lzero_scalar
    # Vector store 4 zeros
    vxorpd  %ymm2, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lzero_j
.Lzero_scalar:
    # Scalar store for remainder
    vxorpd  %xmm2, %xmm2, %xmm2
    movsd   %xmm2, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lzero_j
.Lzero_next_i:
    incq    %rbx
    jmp     .Lzero_i
.Lzero_done:

    # Now compute tmp += alpha * A * B
    # Loop i = 0..ni-1
    xorq    %rbx, %rbx            # i = 0
.L1_i:
    cmpq    %r13, %rbx
    jge     .L1_i_done

    # Loop k = 0..nk-1
    xorq    %rcx, %rcx            # k = 0
.L1_k:
    cmpq    %r15, %rcx
    jge     .L1_k_done

    # Load a = alpha * A[i*nk + k]
    # A base = r9, row i offset = i*nk, element k offset = k
    movq    %r9, %rax
    movq    %rbx, %rdx
    imulq   %r15, %rdx            # rdx = i * nk
    addq    %rcx, %rdx            # rdx = i*nk + k
    movsd   (%rax,%rdx,8), %xmm2  # load A[i*nk + k]
    vmulsd  %xmm0, %xmm2, %xmm2   # multiply by alpha (xmm0 has alpha in low 64 bits)
    vbroadcastsd %xmm2, %ymm2     # broadcast to ymm2 (4 copies)

    # Now vectorized loop over j: tmp[i*nj + j] += a * B[k*nj + j]
    # tmp row base: r8 + i*nj
    movq    %r8, %rax
    movq    %rbx, %rdx
    imulq   %r14, %rdx            # rdx = i * nj
    addq    %r8, %rdx             # rdx = tmp + i*nj
    # B row base: r10 + k*nj
    movq    %r10, %rax
    movq    %rcx, %rsi
    imulq   %r14, %rsi            # rsi = k * nj
    addq    %r10, %rsi            # rsi = B + k*nj

    xorq    %rax, %rax            # j = 0
.L1_j:
    cmpq    %r14, %rax
    jge     .L1_j_done
    leaq    4(%rax), %rdi
    cmpq    %r14, %rdi
    jg      .L1_j_scalar
    # Vectorized: load 4 from B, load 4 from tmp, FMA, store
    vmovupd (%rsi,%rax,8), %ymm3      # load B[k*nj + j .. j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm4   # ymm4 = ymm3 * ymm2 + ymm4? Wait, we need to load tmp first.
    # Actually: tmp += a * B. So we load tmp, then FMA: tmp = a*B + tmp.
    vmovupd (%rdx,%rax,8), %ymm4      # load tmp
    vfmadd231pd %ymm2, %ymm3, %ymm4   # ymm4 = ymm2 * ymm3 + ymm4
    vmovupd %ymm4, (%rdx,%rax,8)      # store tmp
    addq    $4, %rax
    jmp     .L1_j
.L1_j_scalar:
    # Scalar remainder
    movsd   (%rsi,%rax,8), %xmm3      # B element
    mulsd   %xmm2, %xmm3              # a * B
    addsd   (%rdx,%rax,8), %xmm3      # + tmp
    movsd   %xmm3, (%rdx,%rax,8)      # store
    incq    %rax
    jmp     .L1_j
.L1_j_done:
    incq    %rcx
    jmp     .L1_k
.L1_k_done:
    incq    %rbx
    jmp     .L1_i
.L1_i_done:

    # ------------------------------------------------------------
    # Part 2: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # First scale D by beta
    # ------------------------------------------------------------
    xorq    %rbx, %rbx            # i = 0
.Lscale_i:
    cmpq    %r13, %rbx
    jge     .Lscale_done
    # D row base: r12 + i*nl
    movq    %r12, %rdx
    movq    %rbx, %rax
    imulq   %rbp, %rax            # i * nl
    addq    %r12, %rdx            # rdx = D + i*nl
    xorq    %rcx, %rcx            # j = 0
.Lscale_j:
    cmpq    %rbp, %rcx
    jge     .Lscale_next_i
    leaq    4(%rcx), %rax
    cmpq    %rbp, %rax
    jg      .Lscale_scalar
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdx,%rcx,8)
    addq    $4, %rcx
    jmp     .Lscale_j
.Lscale_scalar:
    movsd   (%rdx,%rcx,8), %xmm2
    mulsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx,%rcx,8)
    incq    %rcx
    jmp     .Lscale_j
.Lscale_next_i:
    incq    %rbx
    jmp     .Lscale_i
.Lscale_done:

    # Now accumulate tmp * C into D
    # Loop i = 0..ni-1
    xorq    %rbx, %rbx            # i = 0
.L2_i:
    cmpq    %r13, %rbx
    jge     .L2_i_done

    # Loop k = 0..nj-1
    xorq    %rcx, %rcx            # k = 0
.L2_k:
    cmpq    %r14, %rcx
    jge     .L2_k_done

    # Load t = tmp[i*nj + k]
    movq    %r8, %rax             # tmp base
    movq    %rbx, %rdx
    imulq   %r14, %rdx            # i * nj
    addq    %rcx, %rdx            # i*nj + k
    movsd   (%rax,%rdx,8), %xmm2  # t
    vbroadcastsd %xmm2, %ymm2     # broadcast t

    # D row base: r12 + i*nl
    movq    %r12, %rax
    movq    %rbx, %rdx
    imulq   %rbp, %rdx            # i * nl
    addq    %r12, %rdx            # rdx = D + i*nl
    # C row base: r11 + k*nl
    movq    %r11, %rax
    movq    %rcx, %rsi
    imulq   %rbp, %rsi            # k * nl
    addq    %r11, %rsi            # rsi = C + k*nl

    xorq    %rax, %rax            # j = 0
.L2_j:
    cmpq    %rbp, %rax
    jge     .L2_j_done
    leaq    4(%rax), %rdi
    cmpq    %rbp, %rdi
    jg      .L2_j_scalar
    vmovupd (%rsi,%rax,8), %ymm3      # load C[k*nl + j .. j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm4   # ymm4 = ymm2 * ymm3 + ymm4? Need to load D first.
    vmovupd (%rdx,%rax,8), %ymm4      # load D
    vfmadd231pd %ymm2, %ymm3, %ymm4   # ymm4 = t*C + D
    vmovupd %ymm4, (%rdx,%rax,8)      # store D
    addq    $4, %rax
    jmp     .L2_j
.L2_j_scalar:
    movsd   (%rsi,%rax,8), %xmm3      # C element
    mulsd   %xmm2, %xmm3              # t * C
    addsd   (%rdx,%rax,8), %xmm3      # + D
    movsd   %xmm3, (%rdx,%rax,8)      # store
    incq    %rax
    jmp     .L2_j
.L2_j_done:
    incq    %rcx
    jmp     .L2_k
.L2_k_done:
    incq    %rbx
    jmp     .L2_i
.L2_i_done:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
