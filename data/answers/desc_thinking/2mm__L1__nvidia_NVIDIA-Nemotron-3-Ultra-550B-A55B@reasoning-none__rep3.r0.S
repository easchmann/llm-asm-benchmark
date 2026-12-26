.globl mm2
.type mm2, @function
mm2:
    .cfi_startproc
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    .cfi_endproc

    # Arguments:
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # R8  = alpha, R9 = beta
    # Stack: [rsp+48] = tmp, [rsp+56] = A, [rsp+64] = B, [rsp+72] = C, [rsp+80] = D
    
    movq    %rdi, %r14        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %rbp        # nl
    
    movq    48(%rsp), %r15    # tmp
    movq    56(%rsp), %rsi    # A
    movq    64(%rsp), %rdi    # B
    movq    72(%rsp), %r8     # C
    movq    80(%rsp), %r9     # D
    
    # Broadcast alpha and beta to YMM registers
    vbroadcastsd    %xmm8, %ymm8        # alpha
    vbroadcastsd    %xmm9, %ymm9        # beta
    
    # Save base pointers for D matrix (used in second phase)
    movq    %r9, %r10           # D_base
    
    # =====================================================================
    # PHASE 1: tmp = alpha * A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # For each i in [0, ni):
    #   For each j in [0, nj) step 4:
    #     acc = 0
    #     For k in [0, nk):
    #       a = A[i][k]
    #       b = B[k][j:j+4]
    #       acc += a * b
    #     tmp[i][j:j+4] = alpha * acc
    # =====================================================================
    
    xorq    %rax, %rax          # i = 0
.L_outer_i:
    cmpq    %r14, %rax
    jge     .L_phase1_done
    
    # Prefetch A row for this i (optional, but helps)
    # Compute A row base: A + i * nk
    movq    %rax, %rcx
    imulq   %r12, %rcx          # i * nk
    leaq    (%rsi,%rcx,8), %r11 # A_row = A + i * nk
    
    xorq    %rbx, %rbx          # j = 0
.L_outer_j:
    cmpq    %r13, %rbx
    jge     .L_next_i
    
    # Initialize accumulator to zero
    vxorpd  %ymm0, %ymm0, %ymm0 # acc = 0
    
    xorq    %rcx, %rcx          # k = 0
.L_inner_k:
    cmpq    %r12, %rcx
    jge     .L_store_tmp
    
    # Load A[i][k] - broadcast to YMM
    vmovsd  (%r11,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # a_vec = A[i][k]
    
    # Load B[k][j:j+4] - B is nk x nj, row-major: B[k][j] = B[k*nj + j]
    movq    %rcx, %rdx
    imulq   %r13, %rdx          # k * nj
    leaq    (%rdi,%rdx,8), %rdx # B_row = B + k * nj
    vmovupd (%rdx,%rbx,8), %ymm2 # b_vec = B[k][j:j+4]
    
    # FMA: acc += a * b
    vfmadd231pd %ymm1, %ymm2, %ymm0
    
    incq    %rcx
    jmp     .L_inner_k
    
.L_store_tmp:
    # Multiply by alpha and store to tmp
    vmulpd  %ymm8, %ymm0, %ymm0 # acc *= alpha
    vmovupd %ymm0, (%r15,%rbx,8) # tmp[i][j:j+4] = acc
    
    addq    $4, %rbx            # j += 4
    jmp     .L_outer_j
    
.L_next_i:
    incq    %rax
    jmp     .L_outer_i
    
.L_phase1_done:
    
    # =====================================================================
    # PHASE 2: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # For each i in [0, ni):
    #   For each j in [0, nl) step 4:
    #     acc = beta * D[i][j:j+4]
    #     For k in [0, nj):
    #       t = tmp[i][k]
    #       c = C[k][j:j+4]
    #       acc += t * c
    #     D[i][j:j+4] = acc
    # =====================================================================
    
    xorq    %rax, %rax          # i = 0
.L_outer_i2:
    cmpq    %r14, %rax
    jge     .L_done
    
    # tmp row base: tmp + i * nj
    movq    %rax, %rcx
    imulq   %r13, %rcx          # i * nj
    leaq    (%r15,%rcx,8), %r11 # tmp_row
    
    # D row base: D + i * nl
    movq    %rax, %rcx
    imulq   %rbp, %rcx          # i * nl
    leaq    (%r10,%rcx,8), %r10 # D_row (reuse r10, save original in r8? No, r8 is C)
    # Actually, we need D_base for next iteration. Let's use a different register.
    # r10 currently holds D_base. We'll compute D_row in rdx.
    movq    %r10, %rdx          # D_base
    leaq    (%rdx,%rcx,8), %rdx # D_row
    
    xorq    %rbx, %rbx          # j = 0
.L_outer_j2:
    cmpq    %rbp, %rbx          # nl
    jge     .L_next_i2
    
    # Load beta * D[i][j:j+4]
    vmovupd (%rdx,%rbx,8), %ymm0 # D_val
    vmulpd  %ymm9, %ymm0, %ymm0  # acc = beta * D_val
    
    xorq    %rcx, %rcx          # k = 0
.L_inner_k2:
    cmpq    %r13, %rcx          # nj
    jge     .L_store_D
    
    # Load tmp[i][k] and broadcast
    vmovsd  (%r11,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # t_vec
    
    # Load C[k][j:j+4] - C is nj x nl, row-major: C[k][j] = C[k*nl + j]
    movq    %rcx, %rsi
    imulq   %rbp, %rsi          # k * nl
    leaq    (%r8,%rsi,8), %rsi  # C_row = C + k * nl
    vmovupd (%rsi,%rbx,8), %ymm2 # c_vec
    
    # FMA: acc += t * c
    vfmadd231pd %ymm1, %ymm2, %ymm0
    
    incq    %rcx
    jmp     .L_inner_k2
    
.L_store_D:
    vmovupd %ymm0, (%rdx,%rbx,8) # D[i][j:j+4] = acc
    
    addq    $4, %rbx            # j += 4
    jmp     .L_outer_j2
    
.L_next_i2:
    incq    %rax
    jmp     .L_outer_i2
    
.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2
