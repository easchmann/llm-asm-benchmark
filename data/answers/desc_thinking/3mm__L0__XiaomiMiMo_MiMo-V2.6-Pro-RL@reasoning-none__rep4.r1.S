.section .rodata
.align 16
.Lzero:
    .double 0.0

.section .text
.globl mm3
.type mm3, @function

mm3:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Stack layout after push rbp + mov rbp,rsp + 5 pushes:
    #   8(%rbp)  = A
    #  16(%rbp)  = B
    #  24(%rbp)  = F
    #  32(%rbp)  = C
    #  40(%rbp)  = D
    #  48(%rbp)  = G

    # Save args into callee-saved regs / stack locals
    movq %rdi, %r12        # r12 = ni
    movq %rsi, %r13        # r13 = nj
    movq %rdx, %r14        # r14 = nk
    movq %rbx, -8(%rsp)    # save rbx first? No, we pushQ rbx. Use stack slots below rbp.
    # Actually store extras in the free space below rbp (aligned red zone / our own alloc)
    # We'll just reuse rbp-relative non-positive offsets allocated with sub.

    subq $64, %rsp         # allocate local scratch, keeping 16-byte alignment:
                           # entry rsp%16==8; push rbp -> 0; mov rsp,rbp;
                           # 5 pushes -> rsp is 8 mod 16? Let's track:
                           # after push rbp: rsp align = 0 (16-aligned relative to entry -8 -8 = -16?)
                           # entry: rsp%16 = 8  (retaddr pushed)
                           # push rbp: rsp%16 = 0
                           # 5 pushes: rsp%16 = 8
                           # sub 64: rsp%16 = 8  (still ok, we don't call anything)
                           # We don't call functions so alignment is not critical.

    movq %rcx, -8(%rbp)    # nl
    movq %r8,  -16(%rbp)   # nm
    movq %r9,  -24(%rbp)   # E

    # Convenient aliases:
    # r12 = ni
    # r13 = nj
    # r14 = nk
    # -8(%rbp) = nl
    # -16(%rbp) = nm
    # -24(%rbp) = E
    # 8(%rbp) = A, 16(%rbp) = B, 24(%rbp) = F, 32(%rbp) = C, 40(%rbp) = D, 48(%rbp) = G

    # ============================================================
    # Phase 1:  E = A * B    (ni x nk) * (nk x nj) -> (ni x nj)
    # Loop: i in [0,ni), j in [0,nj), k in [0,nk)
    # ============================================================

    vmovsd .Lzero(%rip), %xmm15

    movq $0, %r10               # i
.L1_i:
    cmpq %r12, %r10
    jge  .L1_i_done

    movq $0, %r11               # j
.L1_j:
    cmpq %r13, %r11
    jge  .L1_j_done

    # E[i*nj + j] addr
    movq %r10, %rax
    imulq %r13, %rax            # i*nj
    addq  %r11, %rax            # + j
    leaq  (%rax, %rax, 8), %rbx
    addq  -24(%rbp), %rbx       # rbx = &E[i,j]

    vmovsd %xmm15, (%rbx)       # E[i,j] = 0

    # A[i,:] base = A + i*nk
    movq  8(%rbp), %rsi
    movq  %r10, %rax
    imulq %r14, %rax
    leaq  (%rsi, %rax, 8), %rsi # rsi = &A[i,0]

    # B[:,j] base = B + j
    movq  16(%rbp), %rdi
    leaq  (%rdi, %r11, 8), %rdi # rdi = &B[0,j]

    movq $0, %rcx
    vpxor %ymm0, %ymm0, %ymm0   # sum = 0
.L1_k:
    cmpq %r14, %rcx
    jge  .L1_k_done

    vmovsd (%rsi), %xmm1
    vmovsd (%rdi), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    addq $8, %rsi
    leaq (%rdi, %r13, 8), %rdi  # stride nj*8
    incq %rcx
    jmp  .L1_k

.L1_k_done:
    vmovsd %xmm0, (%rbx)

    incq %r11
    jmp  .L1_j

.L1_j_done:
    incq %r10
    jmp  .L1_i

.L1_i_done:

    # ============================================================
    # Phase 2:  F = C * D    (nj x nm) * (nm x nl) -> (nj x nl)
    # Loop: i in [0,nj), j in [0,nl), k in [0,nm)
    # ============================================================

    vmovsd .Lzero(%rip), %xmm15

    movq $0, %r10               # i (row of F = row of C), limit = nj
.L2_i:
    cmpq %r13, %r10
    jge  .L2_i_done

    movq $0, %r11               # j (col of F = col of D), limit = nl
.L2_j:
    movq -8(%rbp), %r15         # r15 = nl
    cmpq %r15, %r11
    jge  .L2_j_done

    # F[i*nl + j] addr
    movq %r10, %rax
    imulq %r15, %rax            # i*nl
    addq  %r11, %rax
    leaq  (%rax, %rax, 8), %rdx
    addq  24(%rbp), %rdx        # rdx = &F[i,j]

    vmovsd %xmm15, (%rdx)

    # C[i,:] base = C + i*nm
    movq  32(%rbp), %rsi
    movq  %r10, %rax
    movq  -16(%rbp), %rbx       # nm
    imulq %rbx, %rax
    leaq  (%rsi, %rax, 8), %rsi

    # D[:,j] base = D + j
    movq  40(%rbp), %rdi
    leaq  (%rdi, %r11, 8), %rdi

    movq $0, %rcx
    vpxor %ymm0, %ymm0, %ymm0
.L2_k:
    cmpq %rbx, %rcx
    jge  .L2_k_done

    vmovsd (%rsi), %xmm1
    vmovsd (%rdi), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    addq $8, %rsi
    leaq (%rdi, %r15, 8), %rdi  # stride nl*8
    incq %rcx
    jmp  .L2_k

.L2_k_done:
    vmovsd %xmm0, (%rdx)

    incq %r11
    jmp  .L2_j

.L2_j_done:
    incq %r10
    jmp  .L2_i

.L2_i_done:

    # ============================================================
    # Phase 3:  G = E * F    (ni x nj) * (nj x nl) -> (ni x nl)
    # Loop: i in [0,ni), j in [0,nl), k in [0,nj)
    # ============================================================

    vmovsd .Lzero(%rip), %xmm15

    movq $0, %r10               # i, limit = ni
.L3_i:
    cmpq %r12, %r10
    jge  .L3_i_done

    movq $0, %r11               # j, limit = nl
.L3_j:
    movq -8(%rbp), %r15         # nl
    cmpq %r15, %r11
    jge  .L3_j_done

    # G[i*nl + j] addr
    movq %r10, %rax
    imulq %r15, %rax
    addq  %r11, %rax
    leaq  (%rax, %rax, 8), %rdx
    addq  48(%rbp), %rdx        # rdx = &G[i,j]

    vmovsd %xmm15, (%rdx)

    # E[i,:] base = E + i*nj
    movq  -24(%rbp), %rsi
    movq  %r10, %rax
    imulq %r13, %rax
    leaq  (%rsi, %rax, 8), %rsi

    # F[:,j] base = F + j
    movq  24(%rbp), %rdi
    leaq  (%rdi, %r11, 8), %rdi

    movq $0, %rcx
    vpxor %ymm0, %ymm0, %ymm0
.L3_k:
    cmpq %r13, %rcx
    jge  .L3_k_done

    vmovsd (%rsi), %xmm1
    vmovsd (%rdi), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0

    addq $8, %rsi
    leaq (%rdi, %r15, 8), %rdi  # stride nl*8
    incq %rcx
    jmp  .L3_k

.L3_k_done:
    vmovsd %xmm0, (%rdx)

    incq %r11
    jmp  .L3_j

.L3_j_done:
    incq %r10
    jmp  .L3_i

.L3_i_done:

    # Epilogue
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mm3, .-mm3
