.text
.globl mm2
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta
    # r8=tmp, r9=A, 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D

    movq    %rdi, %r10      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # nl
    movq    %r8, %r14       # tmp
    movq    %r9, %r15       # A
    movq    16(%rbp), %rbx  # B
    movq    24(%rbp), %rcx  # C
    movq    32(%rbp), %rdx  # D

    vmovsd  %xmm0, -8(%rbp)  # alpha
    vmovsd  %xmm1, -16(%rbp) # beta

    # Zero tmp (ni*nj doubles)
    movq    %r10, %rax
    imulq   %r11, %rax       # ni*nj
    xorl    %r9d, %r9d
.Lzero_tmp:
    cmpq    %rax, %r9
    jge     .Lzero_done
    vmovupd %ymm0, (%r14,%r9,8)
    addq    $4, %r9
    jmp     .Lzero_tmp
.Lzero_done:
    vzeroupper

    # First loop: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
    xorl    %eax, %eax      # i
.L1i:
    cmpq    %r10, %rax
    jge     .L1i_end
    movq    %rax, %r8
    imulq   %r12, %r8       # i*nk
    imulq   %r11, %rax      # i*nj (row offset for tmp)
    xorl    %r15d, %r15d    # j (reuse r15 as j)
.L1j:
    cmpq    %r11, %r15
    jge     .L1j_end
    leaq    (%rax,%r15), %rdi   # tmp index = i*nj + j
    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0
    xorl    %r9d, %r9d      # k
.L1k:
    cmpq    %r12, %r9
    jge     .L1k_end
    movq    %r8, %rsi
    addq    %r9, %rsi       # A index = i*nk + k
    vmovsd  (%r15? no, r15 used as j; use separate reg)
    # Use rbx for B, but we need index calculations carefully
    # Recompute: A[i*nk+k] is at (%r15? no, r15 is j)
    # We'll save A base in stack if needed, but we have r9 = A originally,
    # but r9 was overwritten. Let's use a different register for j.
    # Fix: use rbx for j, rcx for C later.
    
    # Reload A base (r9 was overwritten, but we saved it in r15? no, r15 is used for j)
    # We need to preserve A base. Let's use r12 for nk, r13 for nl, rbx for B, rcx for C.
    # Let's put A base in a callee-saved register: rbx is used for B, so use r12? r12 is nk. Use r13? r13 is nl. Use r15? used for j.
    # Best: save A base in a stack slot or use r9 but save j elsewhere.
    
    # Actually let's restructure: use r15 for A base, and use stack for j.
    # No, simpler: keep A in r9, use a different register for j (e.g., rbx is B, use rdi? but rdi is used for tmp index)
    
    # Redo with clear registers:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A, [rsp+16]=B, [rsp+24]=C, [rsp+32]=D
    # We saved them at start:
    # r10=ni, r11=nj, r12=nk, r13=nl, r14=tmp, r15=A, rbx=B, rcx=C (overwritten), rdx=D (overwritten)
    
    # So r15=A, rbx=B, rcx=C (c saved earlier), rdx=D (saved earlier as well)
    # For first loop: we need j, use rbp-? no, we can use r8 or something.
    
    # Let's just use r8 for j (since r8 was saved as tmp, but we have tmp in r14)
    
    # I'll restart with better register allocation:
    
    # Prologue with more careful choices:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta, r8=tmp, r9=A, 16(%rbp)=B, 24(%rbp)=C, 32(%rbp)=D
    movq    %rdi, %r10      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # nl
    movq    %r8, %r14       # tmp
    movq    %r9, %r15       # A
    movq    16(%rbp), %rbx  # B
    movq    24(%rbp), %rcx  # C (keep for second loop)
    movq    32(%rbp), %rdx  # D (keep)
    
    vmovsd  %xmm0, -8(%rbp)  # alpha
    vmovsd  %xmm1, -16(%rbp) # beta
    
    # Zero tmp
    movq    %r10, %rax
    imulq   %r11, %rax
    xorl    %r9d, %r9d
.Lzero:
    cmpq    %rax, %r9
    jge     .Lzero_end
    vmovupd %ymm0, (%r14,%r9,8)
    addq    $4, %r9
    jmp     .Lzero
.Lzero_end:
    vzeroupper
    
    # First loop
    xorl    %eax, %eax      # i
.L1i:
    cmpq    %r10, %rax
    jge     .L1i_end
    movq    %rax, %r8
    imulq   %r12, %r8       # i*nk
    imulq   %r11, %rax      # i*nj (row offset for tmp)
    xorl    %r9d, %r9d      # j (use r9 for j, we can overwrite since A is in r15)
.L1j:
    cmpq    %r11, %r9
    jge     .L1j_end
    leaq    (%rax,%r9), %rdi   # tmp index = i*nj + j
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %rsi, %rsi     # k
.L1k:
    cmpq    %r12, %rsi
    jge     .L1k_end
    movq    %r8, %rdi_tmp?  # use rcx? but rcx holds C. Use rbx? B.
    # Let's use rcx for k? No, rcx holds C. Use rbx? B. Use r12? nk.
    # We'll use rdx for scratch in first loop, but D is important for second. We saved D in rdx already, so we can clobber rdx? Actually we can use rdx for scratch in first loop and reload D at second loop.
    # Better: use rdx as scratch, but we need D later; we can save D on stack.
    
    # Let me save D on stack at the beginning:
    # Actually simpler: compute addresses directly without extra registers.
    
    # A[i*nk+k] address: r15 + (i*nk+k)*8
    # B[k*nj+j] address: rbx + (k*nj+j)*8
    
    movq    %r8, %rdx
    addq    %rsi, %rdx       # i*nk + k
    vmovsd  (%r15,%rdx,8), %xmm1   # A
    movq    %rsi, %rdx
    imulq   %r11, %rdx
    addq    %r9, %rdx         # k*nj + j
    vmovsd  (%rbx,%rdx,8), %xmm2   # B
    vmulsd  %xmm1, %xmm2, %xmm1
    vmulsd  -8(%rbp), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    jmp     .L1k
.L1k_end:
    vmovsd  %xmm0, (%rdi,8)   # tmp[i*nj+j] = sum
    incq    %r9
    jmp     .L1j
.L1j_end:
    incq    %rax
    jmp     .L1i
.L1i_end:
    
    # Second loop
    # Reload D from stack? We saved it in rdx earlier but we clobbered rdx in first loop.
    # Let's reload from stack.
    movq    32(%rbp), %rdx   # D
    movq    24(%rbp), %rcx   # C
    
    xorl    %eax, %eax      # i
.L2i:
    cmpq    %r10, %rax
    jge     .L2i_end
    movq    %rax, %r8
    imulq   %r13, %r8       # i*nl
    imulq   %r11, %rax      # i*nj (for tmp row)
    xorl    %r9d, %r9d      # j
.L2j:
    cmpq    %r13, %r9
    jge     .L2j_end
    leaq    (%r8,%r9), %rdi   # D index = i*nl + j
    vmovsd  (%rdx,%rdi,8), %xmm0
    vmulsd  -16(%rbp), %xmm0, %xmm0   # * beta
    xorl    %rsi, %rsi     # k
.L2k:
    cmpq    %r11, %rsi
    jge     .L2k_end
    # tmp[i*nj + k] = tmp[rax + k]
    leaq    (%rax,%rsi), %rdi_tmp?  # use rcx? 
    # Use rdx for scratch now (we have D in rdx but we can recompute later)
    # Actually we need D for final store. Let's use rcx for scratch? But rcx holds C.
    # Use rbx for scratch? But rbx holds B (not needed in second loop). Yes!
    # Use rbx as scratch.
    movq    %rax, %rbx
    addq    %rsi, %rbx         # i*nj + k (tmp index)
    vmovsd  (%r14,%rbx,8), %xmm1   # tmp[i*nj+k]
    # C[k*nl + j] address: rcx + (k*nl + j)*8
    movq    %rsi, %rbx
    imulq   %r13, %rbx
    addq    %r9, %rbx           # k*nl + j
    vmovsd  (%rcx,%rbx,8), %xmm2   # C
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    jmp     .L2k
.L2k_end:
    vmovsd  %xmm0, (%rdx,%rdi,8)   # D[i*nl+j] updated
    incq    %r9
    jmp     .L2j
.L2j_end:
    incq    %rax
    jmp     .L2i
.L2i_end:
    
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
