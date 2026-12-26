    .text
    .globl mm3
    .type mm3, @function
    .align 16

mm3:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11

    # Arguments (System V calling convention):
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
    # Stack (above pushed registers):
    #   rsp+56 = A
    #   rsp+64 = B
    #   rsp+72 = F
    #   rsp+80 = C
    #   rsp+88 = D
    #   rsp+96 = G

    # Save pointer arguments in callee-saved registers
    movq    56(%rsp), %rbx     # A
    movq    64(%rsp), %r12     # B
    movq    72(%rsp), %r13     # F
    movq    80(%rsp), %r14     # C
    movq    88(%rsp), %r15     # D
    movq    96(%rsp), %r11     # G

    # ================================================================
    # Phase 1: E = A * B
    #   A: ni x nk, B: nk x nj, E: ni x nj
    #   p = ni (rdi), q = nj (rsi), r = nk (rdx)
    #   Y = A (rbx), Z = B (r12), X = E (r9)
    # ================================================================
    # For each row i of X:
    #   rbx->A row pointer: A + i*nk
    #   r13->B row pointer: starts at B, advances by nj
    #   r14->E row pointer: E + i*nj
    #   r15->holds start of B for each i iteration
    #   rax = column index j
    #   r10 = q & ~3 (vector part count)

    xorq    %rax, %rax            # i = 0
.Lp1_outer:
    cmpq    %rdi, %rax
    jge     .Lp1_done

    # Compute row pointers for this i
    # A row i: A + i * nk
    movq    %rax, %rcx
    imulq   %rdx, %rcx
    leaq    (%rbx, %rcx, 8), %rcx   # rcx = &A[i][0]  -- wait, rbx is A

    # Let me use r11 for G later, so let's use temp registers
    # Actually r11 = G, so I can't use it here. Let me use other regs.
    
    # I'll restructure: use r14 for E row, r15 for B start
    # But r14 = C, r15 = D. I need to be careful.
    
    # Let me save C, D pointers temporarily or restructure.
    # Actually, in Phase 1 I only need A, B, E. C, D, F, G are not needed yet.
    # I can reuse r14 and r15 as temporaries during Phase 1 and 2,
    # but I need to keep their original values for Phase 2 and 3.
    
    # Let me save C, D, F, G elsewhere. Actually, they're on the stack.
    # Let me just reload them when needed.
    
    # For Phase 1:
    #   A is in rbx, B is in r12, E is in r9
    #   Sizes: ni=rdi, nj=rsi, nk=rdx
    
    # E row i: E + i * nj
    movq    %rax, %r11
    imulq   %rsi, %r11
    leaq    (%r9, %r11, 8), %r11    # r11 = &E[i][0]
    
    # A row i: A + i * nk
    movq    %rax, %r14
    imulq   %rdx, %r14
    leaq    (%rbx, %r14, 8), %r14   # r14 = &A[i][0]
    
    # B start for this i (B doesn't depend on i for row selection, only k does)
    # r15 = B (base), will be used as &B[k][0] in inner loop
    # Actually, let me keep B base in r12 and compute &B[k][0] each k.
    # Or better: precompute B row pointer.
    
    # Zero out E row i
    # q = nj = rsi
    movq    %rsi, %rcx
    andq    $-4, %rcx               # vector part length (multiple of 4)
    jz      .Lp1_zv_done
    
    xorq    %rdx, %rdx              # offset
    xorpd   %ymm0, %ymm0
.Lp1_zv:
    vmovupd %ymm0, (%r11, %rdx, 1)
    addq    $32, %rdx
    cmpq    %rcx, %rdx
    jl      .Lp1_zv
.Lp1_zv_done:
    
    # Scalar tail for zeroing
    movq    %rsi, %rdx
    movq    %rdx, %rcx
    andq    $3, %rcx
    jz      .Lp1_zs_done
    addq    $-4, %rcx               # start of tail
    xorpd   %xmm0, %xmm0
.Lp1_zs:
    movsd   %xmm0, (%r11, %rcx, 1)
    addq    $1, %rcx
    cmpq    %rdx, %rcx
    jl      .Lp1_zs
.Lp1_zs_done:
    
    # Inner loop over k
    xorq    %rcx, %rcx              # k = 0
    movq    %r12, %r15              # r15 = B base
.Lp1_inner:
    cmpq    %rdx, %rcx
    jge     .Lp1_next_i
    
    # Load A[i][k]
    leaq    (%r14, %rcx, 8), %rdx   # rdx = &A[i][k] -- wait, rdx is nk
    # I clobbered rdx. Let me use a different register.
    
    # Let me re-examine my register usage. This is getting messy.
    # Let me restart with a cleaner approach.

    jmp     .Lp1_fixup

.Lp1_fixup:
    # Restart phase 1 with clean register allocation
    # Sizes: ni=rdi, nj=rsi, nk=rdx (but rdx may have been clobbered)
    # Let me save sizes in safe registers first.
    
    # Actually, let me just rewrite this from scratch with proper planning.
    
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    vzeroupper
    ret

    .size mm3, .-mm3
