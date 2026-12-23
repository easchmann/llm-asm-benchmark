    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp            # align stack to 16 bytes

    # Save original sizes
    movq    %rdi, %rax          # ni
    movq    %rsi, %rbx          # nj
    movq    %rdx, %rbp          # nk
    movq    %rcx, %r14          # nl
    movq    %r8, %r12           # tmp
    movq    %r9, %r13           # A

    # Load stack arguments (after 6 pushes + 1 sub = 56 bytes)
    movq    56(%rsp), %r10      # B
    movq    64(%rsp), %r11      # C
    movq    72(%rsp), %r12      # D (but we'll use r12 for D)

    # Set up registers for phase 1
    # rbx = i (nj), rbp = k (nk), r13 = A row, r12 = tmp row
    movq    $0, %r15            # i = 0
    movq    $0, %r12            # tmp row pointer (start)

phase1_i:
    cmpq    %rax, %r15
    jge     phase1_done

    # Zero tmp row: pointer = tmp + i*nj
    movq    %r15, %rcx
    imulq   %rbx, %rcx
    leaq    (%r8,%rcx,8), %r12  # r12 = &tmp[i][0]
    movq    %r12, %r13          # r13 = tmp row (will advance)

    # zero vector part
    movq    %rbx, %rdx
    andq    $-4, %rdx           # rdx = nj & -4
    xorl    %ecx, %ecx
    vxorpd  %ymm0, %ymm0, %ymm0
zero_vec:
    cmpq    %rdx, %rcx
    jge     zero_scalar
    vmovupd %ymm0, (%r12,%rcx,8)
    addq    $4, %rcx
    jmp     zero_vec
zero_scalar:
    cmpq    %rbx, %rcx
    jge     zero_done
    vmovsd  %xmm0, (%r12,%rcx,8)
    incq    %rcx
    jmp     zero_scalar
zero_done:

    # k-loop: k from 0 to nk-1
    xorl    %ebp, %ebp          # k = 0
    movq    %r10, %r13          # B row pointer (for k=0)
    movq    %r15, %rcx
    imulq   %rbp, %rcx          # A row = A + i*nk (but nk saved in rbp)
    # Actually rbp = nk, so recompute:
    movq    %r15, %rcx
    imulq   %rbp, %rcx
    leaq    (%r9,%rcx,8), %r14  # r14 = &A[i][0]

phase1_k:
    cmpq    %rbp, %rbp          # k < nk?
    # Actually compare k with nk (saved in rbp)
    # rbp is being used as k, so save nk elsewhere
    # Save nk in r11 initially, but r11 is C...
    # We must free up a register, so save nk on stack
    # But we have r14, r15 free. Use r15 as nk.
    # Let's reorganize: r15 = i, nk on stack
    # Actually let's simplify: use r11 for nk temporarily (we'll restore)
    # Better: store nk in rsi? No, rsi is nj.
    # Let's use rbp for k and store nk in rdx? rdx is used.
    # Simplest: push nk on stack, pop later, or use a callee-saved register.
    # We have r12, r13, r14, r15 free. Use r13 for nk.

    # We need to be careful. Let me rewrite with explicit registers.

    # Actually, the easiest fix is to keep nk in rbp and use r14 for A row.
    # But rbp is used for k in phase1. We can use r14 for k and r15 for i.
    # Let me choose: r15 = i, r14 = k, r13 = A row, r12 = tmp row, rbp = nk
    # B row pointer: use r10.

    # Rewrite from scratch to avoid confusion.
    # I'll use:
    # r15 = i (outer loop)
    # r14 = k (inner loop)  
    # r13 = tmp row pointer
    # r12 = A row pointer
    # rbp = nk   (saved)
    # rbx = nj   (saved)
    # r10 = B
    # r11 = C    (saved for phase 2)
    # rsi = nj (saved, also used)

    # Phase 1: tmp = alpha * A * B
    # i from 0 to ni-1
    movq    %rdi, %rax          # ni
    movq    %rsi, %rbx          # nj
    movq    %rdx, %rbp          # nk
    movq    %rcx, %r14          # nl (save)
    movq    $0, %r15            # i = 0

phase1_outer:
    cmpq    %rax, %r15
    jge     phase1_end

    # compute row pointers
    movq    %r15, %rcx
    imulq   %rbx, %rcx
    leaq    (%r8,%rcx,8), %r13  # tmp[i]
    movq    %r15, %rcx
    imulq   %rbp, %rcx
    leaq    (%r9,%rcx,8), %r12  # A[i]

    # zero tmp row
    xorl    %ecx, %ecx
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rbx, %rdx
    andq    $-4, %rdx
zero_v:
    cmpq    %rdx, %rcx
    jge     zero_s
    vmovupd %ymm0, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     zero_v
zero_s:
    cmpq    %rbx, %rcx
    jge     zero_d
    vmovsd  %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     zero_s
zero_d:

    # k-loop
    xorl    %r14d, %r14d        # k = 0
    movq    %r10, %rdx          # B row pointer (start of B)

phase1_kloop:
    cmpq    %rbp, %r14
    jge     phase1_next_i

    # s = alpha * A[i][k]
    vmovsd  (%r12,%r14,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # j-vector loop (j < nj & -4)
    xorl    %ecx, %ecx
    movq    %rbx, %rdi
    andq    $-4, %rdi           # rdi = nj & -4
j_vec:
    cmpq    %rdi, %rcx
    jge     j_scalar
    vmovupd (%rdx,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r13,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     j_vec
j_scalar:
    cmpq    %rbx, %rcx
    jge     j_done
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rcx,8)
    incq    %rcx
    jmp     j_scalar
j_done:

    incq    %r14
    addq    %rbx, %rdx          # next B row
    jmp     phase1_kloop

phase1_next_i:
    incq    %r15
    jmp     phase1_outer

phase1_end:

    # Phase 2: D = beta*D + tmp*C
    # r15 = i, r14 = j, r13 = tmp row, r12 = D row, rbp = nl
    movq    %r14, %rbp          # nl
    movq    $0, %r15            # i = 0
    vbroadcastsd %xmm1, %ymm3   # beta broadcast

    # compute nl & -4
    movq    %rbp, %rdi
    andq    $-4, %rdi

phase2_outer:
    cmpq    %rax, %r15
    jge     phase2_done

    # compute row pointers
    movq    %r15, %rcx
    imulq   %rbx, %rcx
    leaq    (%r8,%rcx,8), %r13  # tmp[i]
    movq    %r15, %rcx
    imulq   %rbp, %rcx
    leaq    (%r12,%rcx,8), %r12 # D[i]  (r12 points to D, but we need to be careful)
    # Actually we need D base pointer, which is at 72(%rsp)
    movq    72(%rsp), %r10      # reload D
    movq    %r15, %rcx
    imulq   %rbp, %rcx
    leaq    (%r10,%rcx,8), %r12 # D[i]

    # scale D row by beta
    xorl    %ecx, %ecx
scale_v:
    cmpq    %rdi, %rcx
    jge     scale_s
    vmovupd (%r12,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rcx,8)
    addq    $4, %rcx
    jmp     scale_v
scale_s:
    cmpq    %rbp, %rcx
    jge     scale_d
    vmovsd  (%r12,%rcx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rcx,8)
    incq    %rcx
    jmp     scale_s
scale_d:

    # j-loop over tmp row
    xorl    %r14d, %r14d        # j = 0
    movq    64(%rsp), %r10      # C base
phase2_j:
    cmpq    %rbx, %r14
    jge     phase2_next_i

    # broadcast tmp[i][j]
    vmovsd  (%r13,%r14,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # l-loop: l from 0 to nl-1
    xorl    %ecx, %ecx
    # C row = C + j*nl
    movq    %r14, %rdx
    imulq   %rbp, %rdx
    leaq    (%r10,%rdx,8), %rdx # C[j]

l_vec:
    cmpq    %rdi, %rcx
    jge     l_scalar
    vmovupd (%rdx,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r12,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rcx,8)
    addq    $4, %rcx
    jmp     l_vec
l_scalar:
    cmpq    %rbp, %rcx
    jge     l_done
    vmovsd  (%rdx,%rcx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r12,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rcx,8)
    incq    %rcx
    jmp     l_scalar
l_done:

    incq    %r14
    jmp     phase2_j

phase2_next_i:
    incq    %r15
    jmp     phase2_outer

phase2_done:
    vzeroupper
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size mm2, .-mm2
