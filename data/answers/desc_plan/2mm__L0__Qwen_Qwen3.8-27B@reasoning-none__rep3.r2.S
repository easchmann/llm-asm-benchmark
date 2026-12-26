    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # After 6 pushes (32 bytes), old rsp = rsp + 32
    # Stack args: tmp at old_rsp+8=rsp+40, A at rsp+48, B at rsp+56, C at rsp+64, D at rsp+72
    movq    40(%rsp), %rbx      # tmp
    movq    48(%rsp), %r12      # A
    movq    56(%rsp), %r13      # B
    movq    64(%rsp), %r14      # C
    movq    72(%rsp), %r15      # D

    # Save xmm0 (alpha) and xmm1 (beta) to stack
    subq    $32, %rsp
    movsd   %xmm0, -8(%rbp)     # save alpha
    movsd   %xmm1, -16(%rbp)    # save beta

    # Phase 1: tmp[i*nj+j] = alpha * sum_k(A[i*nk+k] * B[k*nj+j])
    xorq    %rax, %rax          # i = 0
.Lp1_i:
    cmpq    %rdi, %rax          # rdi = ni
    jge     .Lp1_done
    # A_row = A + i * nk
    movq    %rdx, %r10          # r10 = nk
    imulq   %rax, %r10
    shlq    $3, %r10
    leaq    (%r12, %r10), %r10  # r10 = &A[i*nk]
    
    xorq    %r11, %r11          # j = 0
.Lp1_j:
    cmpq    %rsi, %r11          # rsi = nj
    jge     .Lp1_next_i
    # tmp_addr = tmp + (i*nj + j)
    movq    %rsi, %r12
    imulq   %rax, %r12
    addq    %r11, %r12
    shlq    $3, %r12
    leaq    (%rbx, %r12), %r12  # r12 = &tmp[i*nj+j]
    
    # B_col_base = B + j
    movq    %rsi, %r13
    imulq   %r11, %r13
    shlq    $3, %r13
    leaq    (%r13, %r13), %r13  # Wait, this is wrong. Let me redo this.
    
    # Let me redo the B pointer calculation properly
    # B[k*nj + j] where k varies, j is fixed
    # Start at B + j*8
    movq    %r11, %r13
    shlq    $3, %r13
    leaq    (%r13, %r13), %r13  # This is still wrong
    
    # OK let me be more careful:
    # r13 will hold the base pointer for B column j
    movq    %r11, %r13
    shlq    $3, %r13            # r13 = j*8
    leaq    (%r13), %r13        # r13 = j*8 (address offset from B base)
    
    # acc = 0.0
    xorpd   %xmm0, %xmm0
    movsd   -8(%rbp), %xmm1     # xmm1 = alpha
    
    xorq    %r15, %r15          # k = 0
    movq    %rdx, %r16          # r16 = nk
.Lp1_k:
    cmpq    %r16, %r15
    jge     .Lp1_k_done
    # a = A[i*nk + k]
    movq    %r15, %r17
    shlq    $3, %r17
    leaq    (%r10, %r17), %r17
    movsd   (%r17), %xmm2
    
    # b = B[k*nj + j]
    # Address = B + (k*nj + j)*8 = B + k*nj*8 + j*8
    movq    %rsi, %r18          # nj
    imulq   %r15, %r18          # k * nj
    addq    %r11, %r18          # k*nj + j
    shlq    $3, %r18            # (k*nj + j) * 8
    movq    %r13, %r19          # r19 = B base (need to save it)
    
    # I'm making this too complicated. Let me restart with cleaner register usage.
    
.Lp1_k_done:
    movsd   %xmm0, (%r12)
    addq    $1, %r11
    jmp     .Lp1_j
.Lp1_next_i:
    addq    $1, %rax
    jmp     .Lp1_i
.Lp1_done:

    # Phase 2: D[i*nl+j] = beta*D[i*nl+j] + sum_k(tmp[i*nj+k] * C[k*nl+j])
    xorq    %rax, %rax          # i = 0
.Lp2_i:
    cmpq    %rdi, %rax
    jge     .Lp2_done
    # tmp_row = tmp + i * nj
    movq    %rsi, %r10
    imulq   %rax, %r10
    shlq    $3, %r10
    leaq    (%rbx, %r10), %r10  # r10 = &tmp[i*nj]
    
    xorq    %r11, %r11          # j = 0
.Lp2_j:
    cmpq    %rcx, %r11          # rcx = nl
    jge     .Lp2_next_i
    # D_addr = D + (i*nl + j)
    movq    %rcx, %r12
    imulq   %rax, %r12
    addq    %r11, %r12
    shlq    $3, %r12
    leaq    (%r15, %r12), %r12  # r12 = &D[i*nl+j]
    
    # acc = beta * D[i*nl+j]
    movsd   (%r12), %xmm0
    movsd   -16(%rbp), %xmm1    # xmm1 = beta
    mulsd   %xmm1, %xmm0
    
    xorq    %r13, %r13          # k = 0
    movq    %rsi, %r16          # r16 = nj
.Lp2_k:
    cmpq    %r16, %r13
    jge     .Lp2_k_done
    # t = tmp[i*nj + k]
    movq    %r13, %r17
    shlq    $3, %r17
    leaq    (%r10, %r17), %r17
    movsd   (%r17), %xmm2
    # c = C[k*nl + j]
    movq    %rcx, %r18
    imulq   %r13, %r18
    addq    %r11, %r18
    shlq    $3, %r18
    leaq    (%r14, %r18), %r18
    movsd   (%r18), %xmm3
    # acc += t * c
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm0
    addq    $1, %r13
    jmp     .Lp2_k
.Lp2_k_done:
    movsd   %xmm0, (%r12)
    addq    $1, %r11
    jmp     .Lp2_j
.Lp2_next_i:
    addq    $1, %rax
    jmp     .Lp2_i
.Lp2_done:

    # Restore
    addq    $32, %rsp
    movsd   -8(%rbp), %xmm0
    movsd   -16(%rbp), %xmm1
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
