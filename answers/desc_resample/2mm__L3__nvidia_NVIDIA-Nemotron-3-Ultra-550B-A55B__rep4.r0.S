.globl mm2
.type mm2, @function
mm2:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments (B, C, D) after pushes
    # Original stack: ret at 0, B at 8, C at 16, D at 24.
    # After 6 pushes (48 bytes), they are at 56, 64, 72.
    movq    56(%rsp), %r10        # B
    movq    64(%rsp), %r11        # C
    movq    72(%rsp), %rax        # D

    # Registers now:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %r8  = tmp, %r9  = A
    # %r10 = B, %r11 = C, %rax = D
    # %xmm0 = alpha, %xmm1 = beta

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm0     # ymm0 = alpha (4 copies)
    vbroadcastsd %xmm1, %ymm1     # ymm1 = beta  (4 copies)

    # ---------------------------------------------------------
    # First multiplication: tmp = alpha * A * B
    # ---------------------------------------------------------
    # %rbx = i (0..ni-1)
    # %rbp = tmp_row_ptr (tmp + i*nj)
    # %r12 = A_row_ptr (A + i*nk)
    # %r13 = k (0..nk-1)
    # %r14 = B_row_ptr (B + k*nj)
    # %r15 = j (0..nj-1 step 4)
    # %r8  = tmp_base, %r9 = A_base, %r10 = B_base
    # %rdi = ni, %rsi = nj, %rdx = nk

    movq    %r8, %rbp             # tmp_row_ptr = tmp_base
    movq    %r9, %r12             # A_row_ptr   = A_base
    xorq    %rbx, %rbx            # i = 0

.L_i_loop:
    # Zero tmp row (vectorized)
    xorq    %r15, %r15            # j = 0
    vxorpd  %ymm4, %ymm4, %ymm4   # ymm4 = 0
.L_zero_vec:
    vmovupd %ymm4, (%rbp,%r15,8)
    addq    $4, %r15
    cmpq    %rsi, %r15
    jl      .L_zero_vec
    # Remainder zeroing
.L_zero_rem:
    cmpq    %rsi, %r15
    jge     .L_zero_done
    vmovsd  %xmm4, (%rbp,%r15,8)
    incq    %r15
    jmp     .L_zero_rem
.L_zero_done:

    # k loop
    movq    %r10, %r14            # B_row_ptr = B_base
    xorq    %r13, %r13            # k = 0
.L_k_loop:
    # Load A[i,k] and broadcast
    vmovsd  (%r12,%r13,8), %xmm2
    vbroadcastsd %xmm2, %ymm2     # ymm2 = A_ik

    # Inner j loop (vectorized)
    xorq    %r15, %r15            # j = 0
.L_j_vec:
    vmovupd (%r14,%r15,8), %ymm3      # B_vec
    vmovupd (%rbp,%r15,8), %ymm4      # tmp_vec
    vmulpd  %ymm2, %ymm3, %ymm5       # ymm5 = A_ik * B_vec
    vaddpd  %ymm5, %ymm4, %ymm4       # tmp_vec += ymm5
    vmovupd %ymm4, (%rbp,%r15,8)
    addq    $4, %r15
    cmpq    %rsi, %r15
    jl      .L_j_vec
    # Remainder j loop
.L_j_rem:
    cmpq    %rsi, %r15
    jge     .L_j_done
    vmovsd  (%r14,%r15,8), %xmm3
    vmovsd  (%rbp,%r15,8), %xmm4
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%r15,8)
    incq    %r15
    jmp     .L_j_rem
.L_j_done:

    # Next k
    leaq    (%r14,%rsi,8), %r14     # B_row_ptr += nj*8
    incq    %r13
    cmpq    %rdx, %r13
    jl      .L_k_loop

    # Scale tmp row by alpha
    xorq    %r15, %r15
.L_scale_vec:
    vmovupd (%rbp,%r15,8), %ymm4
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%r15,8)
    addq    $4, %r15
    cmpq    %rsi, %r15
    jl      .L_scale_vec
.L_scale_rem:
    cmpq    %rsi, %r15
    jge     .L_scale_done
    vmovsd  (%rbp,%r15,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%r15,8)
    incq    %r15
    jmp     .L_scale_rem
.L_scale_done:

    # Next i
    leaq    (%rbp,%rsi,8), %rbp     # tmp_row_ptr += nj*8
    leaq    (%r12,%rdx,8), %r12     # A_row_ptr   += nk*8
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L_i_loop

    # ---------------------------------------------------------
    # Second multiplication: D = beta*D + tmp*C
    # ---------------------------------------------------------
    # %rbx = i (0..ni-1)
    # %rbp = tmp_row_ptr (tmp + i*nj)
    # %r12 = D_row_ptr (D + i*nl)
    # %r13 = l_chunk (0..nl-1 step 4)
    # %r14 = j (0..nj-1)
    # %r15 = C_row_ptr (C + j*nl)
    # %r8  = tmp_base, %r11 = C_base, %rax = D_base
    # %rdi = ni, %rsi = nj, %rcx = nl

    movq    %r8, %rbp             # tmp_row_ptr = tmp_base
    movq    %rax, %r12            # D_row_ptr   = D_base
    xorq    %rbx, %rbx            # i = 0

.L_i_loop2:
    xorq    %r13, %r13            # l_chunk = 0
.L_l_loop:
    # Load beta * D[i, l_chunk]
    vmovupd (%r12,%r13,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4   # ymm4 = accumulator

    movq    %r11, %r15            # C_row_ptr = C_base
    xorq    %r14, %r14            # j = 0
.L_j_loop2:
    vmovsd  (%rbp,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2     # ymm2 = tmp_ij
    vmovupd (%r15,%r13,8), %ymm3  # C_vec
    vmulpd  %ymm2, %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    leaq    (%r15,%rcx,8), %r15   # C_row_ptr += nl*8
    incq    %r14
    cmpq    %rsi, %r14
    jl      .L_j_loop2

    vmovupd %ymm4, (%r12,%r13,8)
    addq    $4, %r13
    cmpq    %rcx, %r13
    jl      .L_l_loop

    # Remainder l loop (scalar)
.L_l_rem:
    cmpq    %rcx, %r13
    jge     .L_l_done
    vmovsd  (%r12,%r13,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4   # beta * D
    movq    %r11, %r15            # C_row_ptr = C_base
    xorq    %r14, %r14            # j = 0
.L_j_loop2_rem:
    cmpq    %rsi, %r14
    jge     .L_j_done_rem
    vmovsd  (%rbp,%r14,8), %xmm2
    vmovsd  (%r15,%r13,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm4, %xmm4
    leaq    (%r15,%rcx,8), %r15
    incq    %r14
    jmp     .L_j_loop2_rem
.L_j_done_rem:
    vmovsd  %xmm4, (%r12,%r13,8)
    incq    %r13
    jmp     .L_l_rem
.L_l_done:

    # Next i
    leaq    (%rbp,%rsi,8), %rbp     # tmp_row_ptr += nj*8
    leaq    (%r12,%rcx,8), %r12     # D_row_ptr   += nl*8
    incq    %rbx
    cmpq    %rdi, %rbx
    jl      .L_i_loop2

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2
