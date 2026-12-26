.file "mm2.s"
.globl mm2
.text
.p2align 4

mm2:
    # Parameters (System V ABI):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D
    
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    subq    $16, %rsp
    movsd   %xmm0, -8(%rsp)       # save alpha
    movsd   %xmm1, -16(%rsp)      # save beta

    # Save all arguments to callee-saved or free registers
    movq    %rdi, %r14            # r14 = ni
    movq    %rsi, %r15            # r15 = nj
    movq    %rdx, %r12            # r12 = nk
    movq    %rcx, %rbx            # rbx = nl
    movq    %r8,  %r10            # r10 = tmp
    movq    %r9,  %r11            # r11 = A
    movq    %r10, %rax            # rax = B
    movq    %r11, %rcx            # rcx = C
    movq    %r12, %r8             # r8  = D

    # Part 1: tmp = alpha * A * B
    # tmp[i*nj + j] = alpha * sum_{k=0}^{nk-1} A[i*nk+k] * B[k*nj+j]
    
    cmpq    $0, %r14
    jle     .Lpart2

    movq    $0, %r13              # i = 0
.Louter_i1:
    movq    $0, %r9               # j = 0
.Lmid_j1:
    # Compute tmp_idx = i * nj + j
    movq    %r13, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    
    # Accumulate in xmm0
    xorps   %xmm0, %xmm0
    
    cmpq    $0, %r12
    jle     .Lstore_tmp
    
    movq    $0, %rdx              # k = 0
.Linner_k1:
    # A[i*nk + k]
    movq    %r13, %r8
    imulq   %r12, %r8
    addq    %rdx, %r8
    movsd   (%r11, %r8, 8), %xmm2
    
    # B[k*nj + j]
    movq    %rdx, %r8
    imulq   %r15, %r8
    addq    %r9, %r8
    movsd   (%rax, %r8, 8), %xmm3
    
    mulsd   %xmm3, %xmm2
    mulsd   -8(%rsp), %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %rdx
    cmpq    %r12, %rdx
    jne     .Linner_k1

.Lstore_tmp:
    # Recompute tmp_idx = i * nj + j
    movq    %r13, %rdx
    imulq   %r15, %rdx
    addq    %r9, %rdx
    movsd   %xmm0, (%r10, %rdx, 8)

.Lnext_j1:
    incq    %r9
    cmpq    %r15, %r9
    jne     .Lmid_j1

    incq    %r13
    cmpq    %r14, %r13
    jne     .Louter_i1

.Lpart2:
    # Part 2: D = beta * D + tmp * C
    # D[i*nl + j] = beta * D[i*nl+j] + sum_{k=0}^{nj-1} tmp[i*nj+k] * C[k*nl+j]
    
    cmpq    $0, %r14
    jle     .Ldone

    movq    $0, %r13              # i = 0
.Louter_i2:
    movq    $0, %r9               # j = 0
.Lmid_j2:
    # D_idx = i * nl + j
    movq    %r13, %rdx
    imulq   %rbx, %rdx
    addq    %r9, %rdx
    
    # D[idx] *= beta
    movsd   (%r8, %rdx, 8), %xmm0
    mulsd   -16(%rsp), %xmm0
    
    cmpq    $0, %r15
    jle     .Lstore_D
    
    movq    $0, %rdx              # k = 0
.Linner_k2:
    # tmp[i*nj + k]
    movq    %r13, %r8
    imulq   %r15, %r8
    addq    %rdx, %r8
    movsd   (%r10, %r8, 8), %xmm2
    
    # C[k*nl + j]
    movq    %rdx, %r8
    imulq   %rbx, %r8
    addq    %r9, %r8
    movsd   (%rcx, %r8, 8), %xmm3
    
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm0
    
    incq    %rdx
    cmpq    %r15, %rdx
    jne     .Linner_k2

.Lstore_D:
    # Recompute D_idx = i * nl + j
    movq    %r13, %rdx
    imulq   %rbx, %rdx
    addq    %r9, %rdx
    movsd   %xmm0, (%r8, %rdx, 8)

.Lnext_j2:
    incq    %r9
    cmpq    %rbx, %r9
    jne     .Lmid_j2

    incq    %r13
    cmpq    %r14, %r13
    jne     .Louter_i2

.Ldone:
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size mm2, .-mm2
