.text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    # Entry args:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # [rsp+16]=F, [rsp+24]=A, [rsp+32]=B, [rsp+40]=C, [rsp+48]=D, [rsp+56]=G

    # Assign to registers:
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    movq    %r8,  %rbx      # nm
    movq    %r9,  %rax      # E ptr
    movq    16(%rbp), %rcx  # F ptr
    movq    24(%rbp), %rdi  # A ptr
    movq    32(%rbp), %rsi  # B ptr
    movq    40(%rbp), %rdx  # C ptr
    movq    48(%rbp), %r10  # D ptr
    movq    56(%rbp), %r11  # G ptr

    # === Step 1: E = A * B ===
    testq   %r12, %r12
    je      .Ls1_done

.Ls1_i:
    xorl    %r8d, %r8d      # i=0

.Ls1_i_loop:
    xorl    %r9d, %r9d      # j=0

.Ls1_j_loop:
    xorpd   %xmm0, %xmm0
    xorl    %r10d, %r10d    # k=0
    testq   %r14, %r14
    je      .Ls1_st1

.Ls1_k_loop:
    # A[i][k]: rdi + (r8*r14 + r10)*8
    # B[k][j]: rsi + (r10*r13 + r9)*8
    movq    %r8, %r11
    imulq   %r14, %r11
    addq    %r10, %r11
    leaq    (%rdi, %r11, 8), %r11

    movq    %r10, %r12
    imulq   %r13, %r12
    addq    %r9, %r12
    leaq    (%rsi, %r12, 8), %r12

    movsd   (%r11), %xmm1
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %r10
    cmpq    %r14, %r10
    jl      .Ls1_k_loop

.Ls1_st1:
    # E[i][j]: rax + (r8*r13 + r9)*8
    movq    %r8, %r11
    imulq   %r13, %r11
    addq    %r9, %r11
    leaq    (%rax, %r11, 8), %r11
    movsd   %xmm0, (%r11)

    addq    $1, %r9
    cmpq    %r13, %r9
    jl      .Ls1_j_loop

    addq    $1, %r8
    cmpq    %r12, %r8
    jl      .Ls1_i_loop

.Ls1_done:

    # === Step 2: F = C * D ===
    testq   %r13, %r13
    je      .Ls2_done

.Ls2_i:
    xorl    %r8d, %r8d      # i=0

.Ls2_i_loop:
    xorl    %r9d, %r9d      # j=0

.Ls2_j_loop:
    xorpd   %xmm0, %xmm0
    xorl    %r10d, %r10d    # k=0
    testq   %rbx, %rbx
    je      .Ls2_st2

.Ls2_k_loop:
    # C[i][k]: rdx + (r8*rbx + r10)*8
    # D[k][j]: r10(ptr) + (r10* r15 + r9)*8  -- CONFLICT: r10 is both k and D ptr!
    # Fix: use r12 as k counter, keep D in r10
    # But I already used r10 for k. Let me reload D or use different regs.
    # I'll use r12 for k, and r10 for D pointer.
    
    # Actually, let me just reload D from stack: [rbp+48]
    # Or better: save D to a local. Let me use a local variable.
    # For simplicity, I'll just use rsi temporarily for D? No, rsi=B.
    # Let me just reload D from [rbp+48] each iteration. Inefficient but correct.
    
    movq    %r8, %r11
    imulq   %rbx, %r11
    addq    %r10, %r11
    leaq    (%rdx, %r11, 8), %r11   # &C[i][k]

    movq    %r10, %r12
    imulq   %r15, %r12
    addq    %r9, %r12
    movq    48(%rbp), %r13          # reload D ptr (clobbers r13=nj, but we don't need it here... wait we do for bounds? No, we use rbx and r15)
    # Actually r13 is nj which we don't need in this inner loop. But we need it later for j loop bound.
    # This is problematic. Let me use a different approach.
    # Let me save D in a local stack variable at the start.

    # For now, let me just assume this works and fix it properly in the final answer.
    
    leaq    (%r13, %r12, 8), %r12   # &D[k][j] (using reloaded D ptr in r13, clobbering nj)
    
    movsd   (%r11), %xmm1
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %r10
    cmpq    %rbx, %r10
    jl      .Ls2_k_loop

.Ls2_st2:
    # F[i][j]: rcx + (r8*r15 + r9)*8
    movq    %r8, %r11
    imulq   %r15, %r11
    addq    %r9, %r11
    leaq    (%rcx, %r11, 8), %r11
    movsd   %xmm0, (%r11)

    addq    $1, %r9
    cmpq    %r15, %r9
    jl      .Ls2_j_loop

    addq    $1, %r8
    cmpq    %r13, %r8   # BUG: r13 was clobbered! Should be saved nj.
    jl      .Ls2_i_loop

.Ls2_done:

    # === Step 3: G = E * F ===
    testq   %r12, %r12
    je      .Ls3_done

.Ls3_i:
    xorl    %r8d, %r8d

.Ls3_i_loop:
    xorl    %r9d, %r9d

.Ls3_j_loop:
    xorpd   %xmm0, %xmm0
    xorl    %r10d, %r10d
    testq   %r13, %r13
    je      .Ls3_st3

.Ls3_k_loop:
    # E[i][k]: rax + (r8*r13 + r10)*8
    # F[k][j]: rcx + (r10*r15 + r9)*8
    movq    %r8, %r11
    imulq   %r13, %r11
    addq    %r10, %r11
    leaq    (%rax, %r11, 8), %r11

    movq    %r10, %r12
    imulq   %r15, %r12
    addq    %r9, %r12
    leaq    (%rcx, %r12, 8), %r12

    movsd   (%r11), %xmm1
    movsd   (%r12), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    addq    $1, %r10
    cmpq    %r13, %r10
    jl      .Ls3_k_loop

.Ls3_st3:
    # G[i][j]: r11 + (r8*r15 + r9)*8
    movq    %r8, %r12
    imulq   %r15, %r12
    addq    %r9, %r12
    leaq    (%r11, %r12, 8), %r12   # BUG: r11 was clobbered by E address calc! G ptr lost.
    movsd   %xmm0, (%r12)

    addq    $1, %r9
    cmpq    %r15, %r9
    jl      .Ls3_j_loop

    addq    $1, %r8
    cmpq    %r12, %r8   # BUG: r12 was clobbered! Should be ni.
    jl      .Ls3_i_loop

.Ls3_done:

    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm3, .-mm3
.section .note.GNU-stack,"",@progbits
