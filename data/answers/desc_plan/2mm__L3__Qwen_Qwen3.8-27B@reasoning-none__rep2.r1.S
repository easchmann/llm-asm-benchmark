    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Computes: D = beta * D + alpha * (A * B) * C
#
# Calling convention (System V AMD64):
#   RDI  = ni
#   RSI  = nj
#   RDX  = nk
#   RCX  = nl
#   XMM0 = alpha
#   XMM1 = beta
#   [RSP+8]  = tmp
#   [RSP+16] = A
#   [RSP+24] = B
#   [RSP+32] = C
#   [RSP+40] = D

mm2:
    # Save registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # XMM0 = alpha, XMM1 = beta
    # Pointers on stack

    movq    %rdi, %r12      # r12 = ni
    movq    %rsi, %r13      # r13 = nj
    movq    %rdx, %r14      # r14 = nk
    movq    %rcx, %r15      # r15 = nl

    # Load pointers from stack
    # After push rbp and 5 pushes, RSP has moved down by 48 bytes
    # Original: [RSP]=return addr, [RSP+8]=tmp, [RSP+16]=A, [RSP+24]=B, [RSP+32]=C, [RSP+40]=D
    # New RSP = old RSP - 48
    # So: tmp is at [RSP+56], A at [RSP+64], B at [RSP+72], C at [RSP+80], D at [RSP+88]

    movq    56(%rsp), %r8    # r8 = ptr_tmp
    movq    64(%rsp), %r9    # r9 = ptr_A
    movq    72(%rsp), %r10   # r10 = ptr_B
    movq    80(%rsp), %r11   # r11 = ptr_C
    movq    88(%rsp), %rbx   # rbx = ptr_D

    # Store alpha and beta to stack for broadcast operations
    movsd   %xmm0, -16(%rbp)     # [rbp-16] = alpha
    movsd   %xmm1, -8(%rbp)      # [rbp-8] = beta

    # Phase 1: tmp = A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    #
    # for i in 0..ni-1:
    #   zero out tmp[i] (nj elements)
    #   for k in 0..nk-1:
    #     a = A[i*nk + k]
    #     for j in 0..nj-1:
    #       tmp[i*nj + j] += a * B[k*nj + j]

    # Outer loop: i = 0
    movq    $0, %rcx          # i counter

phase1_loop_i:
    cmpq    %r12, %rcx
    jge     phase1_done

    # Compute base pointer: &tmp[i][0] = r8 + i*nj*8
    movq    %r13, %rax
    imulq   %rcx, %rax          # rax = i * nj
    leaq    0(%r8,%rax,8), %rax # rax = &tmp[i][0]

    # Zero the row: nj doubles
    # Use YMM stores of zero in chunks of 4, then scalar tail
    vpxorq  %ymm0, %ymm0, %ymm0 # ymm0 = 0
    movq    %r13, %rdx           # rdx = nj (count for zeroing)

zero_vec_loop:
    cmpq    $4, %rdx
    jl      zero_tail_start
    vmovupd %ymm0, 0(%rax)
    addq    $32, %rax
    subq    $4, %rdx
    jmp     zero_vec_loop
zero_tail_start:
    testq   %rdx, %rdx
    je      zero_done
zero_tail_loop:
    testq   %rdx, %rdx
    je      zero_done
    movsd   0(%rax), %xmm0
    movsd   %xmm0, 0(%rax)      # This doesn't zero; let me fix
    # Actually, let me just store zero scalar
    movsd   0(%rax), %xmm0
    # I need to store zero. Let me use a different approach
    # For tail, store 0.0 scalar
    # I'll just do: set 0(%rax) = 0.0
    # But I can't use movsd with immediate 0.0 directly in AT&T for x86-64?
    # Actually, I can use: movsd $0.0, 0(%rax) but the assembler might not accept immediate
    # Let me use a register with zero
    vpxorq  %xmm1, %xmm1, %xmm1 # xmm1 = 0
    movsd   %xmm1, 0(%rax)
    addq    $8, %rax
    decq    %rdx
    jmp     zero_tail_loop
zero_done:

    # Now for each k in 0..nk-1:
    #   a = A[i*nk + k]
    #   for j in 0..nj-1: tmp[i*nj+j] += a * B[k*nj+j]
    movq    $0, %rdx             # k counter

phase1_loop_k:
    cmpq    %r14, %rdx
    jge     phase1_next_i

    # a = A[i*nk + k]
    # &A[i][k] = r9 + (i*nk + k)*8
    movq    %r14, %r11
    imulq   %rcx, %r11           # r11 = i * nk
    addq    %rdx, %r11           # r11 = i*nk + k
    leaq    0(%r9,%r11,8), %r11  # r11 = &A[i][k]

    # Broadcast a to ymm0
    vbroadcastsd 0(%r11), %ymm0

    # Recompute &tmp[i][0]
    movq    %r13, %rax
    imulq   %rcx, %rax
    leaq    0(%r8,%rax,8), %rax  # rax = &tmp[i][0]

    # B row k: &B[k][0] = r10 + k*nj*8
    movq    %r13, %r11
    imulq   %rdx, %r11
    leaq    0(%r10,%r11,8), %r11 # r11 = &B[k][0]

    # Loop over j, 4 at a time
    movq    %r13, %rsi           # rsi = nj (count)

phase1_j_vec_loop:
    cmpq    $4, %rsi
    jl      phase1_j_tail_start
    # Load B[k][j..j+3]
    vmovupd 0(%r11), %ymm1
    # Multiply by a (ymm0)
    vmulpd  %ymm0, %ymm1, %ymm1
    # Load tmp[i][j..j+3]
    vmovupd 0(%rax), %ymm2
    # Add
    vaddpd  %ymm1, %ymm2, %ymm2
    # Store back
    vmovupd %ymm2, 0(%rax)
    # Advance
    addq    $32, %rax
    addq    $32, %r11
    subq    $4, %rsi
    jmp     phase1_j_vec_loop
phase1_j_tail_start:
    testq   %rsi, %rsi
    je      phase1_next_k
    # Handle remaining 1-3 elements
phase1_j_tail_loop:
    testq   %rsi, %rsi
    je      phase1_next_k
    # Scalar: tmp[i][j] += a * B[k][j]
    movsd   0(%r11), %xmm1       # B[k][j]
    vmulpd  %xmm0, %xmm1, %xmm1  # a * B[k][j]
    movsd   0(%rax), %xmm2
    vaddpd  %xmm1, %xmm2, %xmm2
    movsd   %xmm2, 0(%rax)
    addq    $8, %rax
    addq    $8, %r11
    decq    %rsi
    jmp     phase1_j_tail_loop
phase1_next_k:
    incq    %rdx
    jmp     phase1_loop_k
phase1_next_i:
    incq    %rcx
    jmp     phase1_loop_i
phase1_done:

    # Phase 2: D = beta * D + alpha * (tmp * C)
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    #
    # for i in 0..ni-1:
    #   for l in 0..nl-1: D[i*nl+l] *= beta
    #   for j in 0..nj-1:
    #     t = tmp[i*nj+j]
    #     for l in 0..nl-1: D[i*nl+l] += alpha * t * C[j*nl+l]

    movq    $0, %rcx             # i counter

phase2_loop_i:
    cmpq    %r12, %rcx
    jge     phase2_done

    # Scale D[i] by beta
    # &D[i][0] = rbx + i*nl*8
    movq    %r15, %rax
    imulq   %rcx, %rax
    leaq    0(%rbx,%rax,8), %rax # rax = &D[i][0]

    # Multiply nl elements by beta
    # Broadcast beta from stack
    vbroadcastsd -8(%rbp), %ymm3 # ymm3 = beta (broadcast)
    movq    %r15, %rsi           # rsi = nl (count)

scale_D_vec_loop:
    cmpq    $4, %rsi
    jl      scale_D_tail_start
    vmovupd 0(%rax), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4  # *= beta
    vmovupd %ymm4, 0(%rax)
    addq    $32, %rax
    subq    $4, %rsi
    jmp     scale_D_vec_loop
scale_D_tail_start:
    testq   %rsi, %rsi
    je      scale_D_done
scale_D_tail_loop:
    testq   %rsi, %rsi
    je      scale_D_done
    movsd   0(%rax), %xmm4
    vmulpd  %xmm1, %xmm4, %xmm4  # * beta
    movsd   %xmm4, 0(%rax)
    addq    $8, %rax
    decq    %rsi
    jmp     scale_D_tail_loop
scale_D_done:

    # Now for each j in 0..nj-1:
    #   t = tmp[i*nj + j]
    #   for l in 0..nl-1: D[i*nl+l] += alpha * t * C[j*nl+l]
    movq    $0, %rdx             # j counter

phase2_loop_j:
    cmpq    %r13, %rdx
    jge     phase2_next_i2

    # t = tmp[i*nj + j]
    # &tmp[i][j] = r8 + (i*nj + j)*8
    movq    %r13, %r11
    imulq   %rcx, %r11           # r11 = i*nj
    addq    %rdx, %r11           # r11 = i*nj + j
    leaq    0(%r8,%r11,8), %r11  # r11 = &tmp[i][j]
    movsd   0(%r11), %xmm0       # xmm0 = t

    # Compute factor = alpha * t
    movsd   -16(%rbp), %xmm3     # xmm3 = alpha
    vmulpd  %xmm0, %xmm3, %xmm3  # xmm3 = alpha * t
    # Store to stack for broadcast
    movsd   %xmm3, -24(%rbp)
    vbroadcastsd -24(%rbp), %ymm0 # ymm0 = alpha*t (broadcast)

    # &D[i][0]
    movq    %r15, %rax
    imulq   %rcx, %rax
    leaq    0(%rbx,%rax,8), %rax # rax = &D[i][0]

    # &C[j][0] = r11 is wrong, r11 was used. Reload ptr_C
    movq    80(%rsp), %r11       # r11 = ptr_C
    # &C[j][0] = r11 + j*nl*8
    movq    %r15, %rsi
    imulq   %rdx, %rsi           # rsi = j*nl
    leaq    0(%r11,%rsi,8), %rsi # rsi = &C[j][0]

    # Loop over l, 4 at a time
    movq    %r15, %r10           # r10 = nl (count)

phase2_l_vec_loop:
    cmpq    $4, %r10
    jl      phase2_l_tail_start
    vmovupd 0(%rsi), %ymm1       # C[j][l..l+3]
    vmulpd  %ymm0, %ymm1, %ymm1  # * (alpha*t)
    vmovupd 0(%rax), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, 0(%rax)
    addq    $32, %rax
    addq    $32, %rsi
    subq    $4, %r10
    jmp     phase2_l_vec_loop
phase2_l_tail_start:
    testq   %r10, %r10
    je      phase2_next_j
    # Scalar tail
phase2_l_tail_loop:
    testq   %r10, %r10
    je      phase2_next_j
    movsd   0(%rsi), %xmm1       # C[j][l]
    movsd   -24(%rbp), %xmm2     # alpha*t
    vmulpd  %xmm2, %xmm1, %xmm1  # (alpha*t) * C[j][l]
    movsd   0(%rax), %xmm3
    vaddpd  %xmm1, %xmm3, %xmm3
    movsd   %xmm3, 0(%rax)
    addq    $8, %rax
    addq    $8, %rsi
    decq    %r10
    jmp     phase2_l_tail_loop
phase2_next_j:
    incq    %rdx
    jmp     phase2_loop_j
phase2_next_i2:
    incq    %rcx
    jmp     phase2_loop_i
phase2_done:

    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
