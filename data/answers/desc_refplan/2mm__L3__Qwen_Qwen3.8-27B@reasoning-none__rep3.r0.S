.file "mm2.s"
.text
.globl mm2
.type mm2, @function

# System V ABI x86-64:
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
# xmm0=alpha, xmm1=beta
# stack: B, C, D

mm2:
    # Save callee-saved registers and push B, C, D onto stack for easier access
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # Now stack: [rsp]=rbx, [rsp+8]=rbp, [rsp+16]=r12, [rsp+24]=r13, [rsp+32]=r14, [rsp+40]=r15
    # B is at [rsp+48], C at [rsp+56], D at [rsp+64]
    
    movq 48(%rsp), %r10    # B
    movq 56(%rsp), %r11    # C
    movq 64(%rsp), %r12    # D
    
    # Keep alpha in xmm0, beta in xmm1
    
    # ===== Phase 1: tmp = alpha * A * B =====
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # For each i in [0, ni):
    #   For each j in [0, nj):
    #     tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    
    movq %rsi, %r9         # r9 = nj
    leaq (, %r9, 1), %r13  # tmp row pointer base: tmp + i*nj
    # Actually, let's restructure. Let me use rbx as i loop.
    
    # Let me be more careful with register allocation:
    # Phase 1:
    #   rbx = i (row index of A/tmp)
    #   rbp = k (column index of A / row index of B)
    #   rax = j (column index of tmp/B)
    #   r13 = &tmp[i][0]
    #   r14 = &A[i][0]
    #   r15 = &B[k][0]
    #   r9 = nj (for loop bounds)
    #   rdx = nk (already has nk)
    
    # We need alpha broadcast in ymm3 for use
    vmovsd %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3   # ymm3 = alpha
    
    # Zero tmp: for i in [0, ni), for j in [0, nj), tmp[i][j] = 0
    # Actually, we'll compute tmp[i][j] = alpha * A[i][k] * B[k][j] summed over k.
    # We need to zero each tmp row before accumulating.
    
    movq $0, %rbx
.Lzero_tmp_outer:
    cmpq %rdi, %rbx
    jge .Lzero_tmp_done
    leaq (%r8, %rbx, 1), %r13  # r13 = tmp + i*nj*8... wait, need to multiply by 8
    # tmp + i*nj, then each element is 8 bytes
    movq %rsi, %r14
    imulq %rbx, %r14
    leaq (%r8, %r14, 8), %r13  # r13 = &tmp[i][0]
    
    # Zero the row: nj doubles
    leaq (%r13, %rsi, 8), %r15  # end of row
    movapd %xmm0, %xmm0         # zero xmm0 temporarily? No, we need alpha.
    # Let's use a different approach: vpxor %ymm0, %ymm0
    vpxor %ymm0, %ymm0
    .Lzero_tmp_inner:
        movq %r13, %rax
        andq $-32, %rax
        cmpq %rax, %r13
        je .Lzero_tmp_scalar
        vmovdqu %ymm0, (%r13)
        addq $32, %r13
        cmpq %r13, %r15
        jb .Lzero_tmp_inner
    .Lzero_tmp_scalar:
        cmpq %r13, %r15
        je .Lzero_tmp_next
        movsd %xmm0, (%r13)
        addq $8, %r13
        jmp .Lzero_tmp_scalar
    .Lzero_tmp_next:
    incq %rbx
    jmp .Lzero_tmp_outer
.Lzero_tmp_done:
    
    # Now compute tmp = alpha * A * B
    # For i in [0, ni):
    #   For j in [0, nj):
    #     sum = 0
    #     For k in [0, nk):
    #       sum += alpha * A[i][k] * B[k][j]
    #     tmp[i][j] = sum
    # 
    # Actually, let me restructure to avoid re-reading A[i][k] for each j.
    # Better: for each i, for each k, for each j: tmp[i][j] += alpha * A[i][k] * B[k][j]
    
    movq $0, %rbx               # i
.Lp1_outer:
    cmpq %rdi, %rbx
    jge .Lp1_done
    
    # r13 = &tmp[i][0]
    movq %rsi, %r14
    imulq %rbx, %r14
    leaq (%r8, %r14, 8), %r13
    
    # r14 = &A[i][0]
    movq %rdx, %r15             # nk
    imulq %rbx, %r15
    leaq (%r9, %r15, 8), %r14   # A + i*nk
    
    # k loop
    movq $0, %rbp               # k
.Lp1_k:
    cmpq %rdx, %rbp             # nk
    jge .Lp1_next_i
    
    # s = alpha * A[i][k]
    movsd 8(%r14, %rbp, 8), %xmm0   # A[i][k] -- wait, we overwrote r14. Let me use r15 for A row.
    
    # Let me redo. I'll use:
    # r13 = &tmp[i][0]
    # r14 = &A[i][0]  
    # r15 = &B[k][0]
    
    # r14 should be &A[i][0]. Let me fix.
    movq %rdx, %rax             # nk
    imulq %rbx, %rax
    leaq (%r9, %rax, 8), %r14   # r14 = &A[i][0]
    
    # r15 = &B[k][0]
    movq %rsi, %rax             # nj
    imulq %rbp, %rax
    leaq (%r10, %rax, 8), %r15  # r15 = &B[k][0]
    
    # s = alpha * A[i][k]
    movsd 8(%r14, %rbp, 8), %xmm0   # A[i][k]
    vmulsd %ymm3, %xmm0, %xmm0      # alpha * A[i][k]
    vbroadcastsd %xmm0, %ymm2       # ymm2 = broadcast of s
    
    # Now for each j in [0, nj): tmp[i][j] += ymm2 * B[k][j]
    # r13 points to tmp[i][0], r15 points to B[k][0]
    # Vector loop over j
    leaq (%r15, %rsi, 8), %rax     # end of B row
    .Lp1_j_vec:
        movq %r15, %rcx
        andq $-32, %rcx
        cmpq %rcx, %r15
        je .Lp1_j_scalar
        vmovdqu (%r15), %ymm4
        vmulpd %ymm2, %ymm4, %ymm4
        vmovdqu (%r13), %ymm5
        vaddpd %ymm5, %ymm4, %ymm5
        vmovdqu %ymm5, (%r13)
        addq $32, %r13
        addq $32, %r15
        cmpq %r15, %rax
        jb .Lp1_j_vec
    .Lp1_j_scalar:
        cmpq %r15, %rax
        je .Lp1_j_done
        movsd (%r15), %xmm4
        vmulsd %xmm0, %xmm4, %xmm4
        movsd (%r13), %xmm5
        vaddsd %xmm5, %xmm4, %xmm5
        movsd %xmm5, (%r13)
        addq $8, %r13
        addq $8, %r15
        jmp .Lp1_j_scalar
    .Lp1_j_done:
    
    incq %rbp
    jmp .Lp1_k
.Lp1_next_i:
    incq %rbx
    jmp .Lp1_outer
.Lp1_done:
    
    # ===== Phase 2: D = beta * D + tmp * C =====
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # For each i in [0, ni):
    #   For each l in [0, nl):
    #     D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
    
    # First, scale D by beta:
    # For each i in [0, ni):
    #   For each l in [0, nl):
    #     D[i][l] *= beta
    
    movq $0, %rbx               # i
.Lp2_scale_outer:
    cmpq %rdi, %rbx
    jge .Lp2_scale_done
    
    # r14 = &D[i][0]
    movq %rcx, %r15             # nl
    imulq %rbx, %r15
    leaq (%r12, %r15, 8), %r14  # r14 = &D[i][0]
    
    # beta is in xmm1
    leaq (%r14, %rcx, 8), %rax  # end of D row
    .Lp2_scale_vec:
        movq %r14, %rcx
        andq $-32, %rcx
        cmpq %rcx, %r14
        je .Lp2_scale_scalar
        vmovdqu (%r14), %ymm0
        vmulpd %ymm1, %ymm0, %ymm0
        vmovdqu %ymm0, (%r14)
        addq $32, %r14
        cmpq %r14, %rax
        jb .Lp2_scale_vec
    .Lp2_scale_scalar:
        cmpq %r14, %rax
        je .Lp2_scale_next
        movsd (%r14), %xmm0
        vmulsd %xmm1, %xmm0, %xmm0
        movsd %xmm0, (%r14)
        addq $8, %r14
        jmp .Lp2_scale_scalar
    .Lp2_scale_next:
    incq %rbx
    jmp .Lp2_scale_outer
.Lp2_scale_done:
    
    # Now add tmp * C to D:
    # For each i in [0, ni):
    #   For each l in [0, nl):
    #     D[i][l] += sum_j tmp[i][j] * C[j][l]
    
    movq $0, %rbx               # i
.Lp2_outer:
    cmpq %rdi, %rbx
    jge .Lp2_done
    
    # r13 = &tmp[i][0]
    movq %rsi, %r15
    imulq %rbx, %r15
    leaq (%r8, %r15, 8), %r13
    
    # r14 = &D[i][0]
    movq %rcx, %r15
    imulq %rbx, %r15
    leaq (%r12, %r15, 8), %r14
    
    # j loop over nj
    movq $0, %rbp               # j
.Lp2_j:
    cmpq %rsi, %rbp             # nj
    jge .Lp2_next_i
    
    # val = tmp[i][j]
    movsd 8(%r13, %rbp, 8), %xmm0   # tmp[i][j]
    vbroadcastsd %xmm0, %ymm2       # ymm2 = broadcast
    
    # r15 = &C[j][0]
    movq %rcx, %rax             # nl
    imulq %rbp, %rax
    leaq (%r11, %rax, 8), %r15  # r15 = &C[j][0]
    
    # For each l in [0, nl): D[i][l] += ymm2 * C[j][l]
    leaq (%r15, %rcx, 8), %rax  # end of C row
    .Lp2_l_vec:
        movq %r15, %rcx
        andq $-32, %rcx
        cmpq %rcx, %r15
        je .Lp2_l_scalar
        vmovdqu (%r15), %ymm4
        vmulpd %ymm2, %ymm4, %ymm4
        vmovdqu (%r14), %ymm5
        vaddpd %ymm5, %ymm4, %ymm5
        vmovdqu %ymm5, (%r14)
        addq $32, %r14
        addq $32, %r15
        cmpq %r15, %rax
        jb .Lp2_l_vec
    .Lp2_l_scalar:
        cmpq %r15, %rax
        je .Lp2_l_done
        movsd (%r15), %xmm4
        vmulsd %xmm0, %xmm4, %xmm4
        movsd (%r14), %xmm5
        vaddsd %xmm5, %xmm4, %xmm5
        movsd %xmm5, (%r14)
        addq $8, %r14
        addq $8, %r15
        jmp .Lp2_l_scalar
    .Lp2_l_done:
    
    incq %rbp
    jmp .Lp2_j
.Lp2_next_i:
    incq %rbx
    jmp .Lp2_outer
.Lp2_done:
    
    # Restore and return
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size mm2, .-mm2
