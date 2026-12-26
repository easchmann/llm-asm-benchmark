    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack pointers
    # 8(%rsp) = A
    # 16(%rsp) = B
    # 24(%rsp) = F
    # 32(%rsp) = C
    # 40(%rsp) = D
    # 48(%rsp) = G
    # r9 = E

    # Move pointers to registers
    movq    8(%rsp), %r10       # A
    movq    16(%rsp), %r11      # B
    movq    24(%rsp), %r12      # F
    movq    32(%rsp), %r13      # C
    movq    40(%rsp), %r14      # D
    movq    48(%rsp), %r15      # G

    # Save dimensions
    movq    %rdi, %rbx          # ni
    movq    %rsi, %rbp          # nj
    # rdx = nk
    # rcx = nl
    # r8 = nm

    # ---------------------------------------------------------
    # Part 1: E = A * B
    # ---------------------------------------------------------
    
    xorq    %rdi, %rdi          # i (ni)
.Lp1_i:
    cmpq    %rdi, %rbx
    jge     .Lp1_done
    
    # Zero row E[i, :]
    movq    %rdi, %rax
    imulq   %rbp, %rax          # i * nj
    leaq    (%r9, %rax, 8), %rax
    
    xorq    %rsi, %rsi
.Lp1_zero:
    cmpq    %rsi, %rbp
    je      .Lp1_zero_done
    movq    %rbp, %r9_scratch
    subq    %rsi, %r9_scratch
    cmpq    $4, %r9_scratch
    jb      .Lp1_zero_s
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rsi, 8)
    addq    $4, %rsi
    jmp     .Lp1_zero
.Lp1_zero_s:
    vmovq   $0, %xmm0
    vmovsd  %xmm0, (%rax, %rsi, 8)
    addq    $1, %rsi
    jmp     .Lp1_zero
.Lp1_zero_done:

    xorq    %rsi, %rsi          # k (nk)
.Lp1_k:
    cmpq    %rsi, %rdx
    je      .Lp1_i_end
    
    # Load A[i, k]
    movq    %rdi, %temp_idx
    imulq   %rdx, %temp_idx
    addq    %rsi, %temp_idx
    vmovsd  (%r10, %temp_idx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    xorq    %rax, %rax          # j (nj)
.Lp1_j:
    cmpq    %rax, %rbp
    je      .Lp1_k_end
    
    # B[k, j] and E[i, j]
    movq    %rsi, %b_idx
    imulq   %rbp, %b_idx
    addq    %rax, %b_idx
    
    movq    %rdi, %e_idx
    imulq   %rbp, %e_idx
    addq    %rax, %e_idx
    
    vmovupd (%r11, %b_idx, 8), %ymm1
    vmovupd (%r9, %e_idx, 8), %ymm2 # Careful, r9 modified?
                                    # Let's keep E in r15 and G in stack for part 1? No.
                                    # Use %r9 for E faithfully.
    
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r9, %e_idx, 8)
    
    addq    $4, %rax
    jmp     .Lp1_j
    
.Lp1_k_end:
    addq    $1, %rsi
    jmp     .Lp1_k

.Lp1_i_end:
    addq    $1, %rdi
    jmp     .Lp1_i

.Lp1_done:
    # ---------------------------------------------------------
    # Part 2: F = C * D  (Uses r12 for F, r13 for C, r14 for D)
    # ---------------------------------------------------------
    # rdi (i) runs nj
    # rsi (k) runs nm
    # rax (j) runs nl
    
    xorq    %rdi, %rdi
.Lp2_i:
    cmpq    %rdi, %rbp
    jge     .Lp2_done
    
    # Zero row F[i, :]
    movq    %rdi, %rax
    imulq   %rcx, %rax
    leaq    (%r12, %rax, 8), %rax
    
    xorq    %rsi, %rsi
.Lp2_zero:
    cmpq    %rsi, %rcx
    je      .Lp2_zero_done
    vmovq   $0, %xmm0 # reuse scalar zero
    vmovsd  %xmm0, (%rax, %rsi, 8) # simple loop ok
    addq    $1, %rsi
    jmp     .Lp2_zero
.Lp2_zero_done:

    xorq    %rsi, %rsi
.Lp2_k:
    cmpq    %rsi, %r8
    je      .Lp2_i_end
    
    # Load C[i, k]
    movq    %rdi, %temp_idx
    imulq   %r8, %temp_idx
    addq    %rsi, %temp_idx
    vmovsd  (%r13, %temp_idx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    xorq    %rax, %rax
.Lp2_j:
    cmpq    %rax, %rcx
    je      .Lp2_k_end
    
    # D[k, j] and F[i, j]
    movq    %rsi, %d_idx
    imulq   %rcx, %d_idx
    addq    %rax, %d_idx
    
    movq    %rdi, %f_idx
    imulq   %rcx, %f_idx
    addq    %rax, %f_idx
    
    vmovupd (%r14, %d_idx, 8), %ymm1
    vmovupd (%r12, %f_idx, 8), %ymm2
    
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r12, %f_idx, 8)
    
    addq    $4, %rax
    jmp     .Lp2_j
    
.Lp2_k_end:
    addq    $1, %rsi
    jmp     .Lp2_k
    
.Lp2_i_end:
    addq    $1, %rdi
    jmp     .Lp2_i

.Lp2_done:
    # ---------------------------------------------------------
    # Part 3: G = E * F
    # rdi (i) runs ni (rbx)
    # rsi (k) runs nj (rbp)
    # rax (j) runs nl (rcx)
    # ---------------------------------------------------------
    
    xorq    %rdi, %rdi
.Lp3_i:
    cmpq    %rdi, %rbx
    jge     .Lepilogue
    
    # Zero G row
    movq    %rdi, %rax
    imulq   %rcx, %rax
    leaq    (%r15, %rax, 8), %rax
    
    xorq    %rsi, %rsi
.Lp3_zero:
    cmpq    %rsi, %rcx
    je      .Lp3_zero_done
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax, %rsi, 8)
    addq    $4, %rsi
    jmp     .Lp3_zero
.Lp3_zero_done:

    xorq    %rsi, %rsi
.Lp3_k:
    cmpq    %rsi, %rbp
    je      .Lp3_i_end
    
    # Load E[i, k] (E is r9)
    movq    %rdi, %temp_idx
    imulq   %rbp, %temp_idx
    addq    %rsi, %temp_idx
    vmovsd  (%r9, %temp_idx, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    
    xorq    %rax, %rax
.Lp3_j:
    cmpq    %rax, %rcx
    je      .Lp3_k_end
    
    # F[k, j] and G[i, j]
    movq    %rsi, %f_idx
    imulq   %rcx, %f_idx
    addq    %rax, %f_idx
    
    movq    %rdi, %g_idx
    imulq   %rcx, %g_idx
    addq    %rax, %g_idx
    
    vmovupd (%r12, %f_idx, 8), %ymm1
    vmovupd (%r15, %g_idx, 8), %ymm2
    
    vmulpd  %ymm1, %ymm0, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r15, %g_idx, 8)
    
    addq    $4, %rax
    jmp     .Lp3_j
    
.Lp3_k_end:
    addq    $1, %rsi
    jmp     .Lp3_k
    
.Lp3_i_end:
    addq    $1, %rdi
    jmp     .Lp3_i

.Lepilogue:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
