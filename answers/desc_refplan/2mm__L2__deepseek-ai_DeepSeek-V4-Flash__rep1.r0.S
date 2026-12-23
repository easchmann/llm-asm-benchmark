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
    subq    $8, %rsp            # align stack to 16 bytes after pushes (6*8=48, +8=56)

    # Load stack arguments
    movq    56(%rsp), %r10      # B
    movq    64(%rsp), %r11      # C
    movq    72(%rsp), %r12      # D

    # Preserve original sizes for later use
    movq    %rdi, %rax          # save ni in rax
    movq    %rsi, %rbx          # save nj in rbx (will be overwritten later)

    # Phase 1: tmp = alpha * A * B
    movq    %rdi, %rbx          # i = 0 (ni rows)
    movq    %r8, %r13           # tmp row pointer
    movq    %r9, %r14           # A row pointer
    xorl    %ebp, %ebp          # k = 0

    # Compute nj & -4 for vector loop
    movq    %rsi, %r9
    andq    $-4, %r9            # r9 = vector limit

phase1_i_loop:
    cmpq    %rbx, %rax          # check if i < ni? Actually using rax = ni, rbx = i
    jge     1f
    jmp     phase1_done
1:
    # Zero tmp row (vector + scalar)
    xorl    %ecx, %ecx          # j = 0
    vxorpd  %ymm0, %ymm0, %ymm0 # zero vector
zero_tmp_vec:
    cmpq    %r9, %rcx
    jge     zero_tmp_scalar
    vmovupd %ymm0, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     zero_tmp_vec
zero_tmp_scalar:
    cmpq    %rsi, %rcx
    jge     zero_tmp_done
    vmovsd  %xmm0, (%r13,%rcx,8)
    incq    %rcx
    jmp     zero_tmp_scalar
zero_tmp_done:

    # k-loop
    movq    %rbp, %r15          # B row pointer for k=0
    xorl    %ebp, %ebp          # k = 0

phase1_k_loop:
    cmpq    %rdx, %rbp          # k < nk?
    jge     phase1_next_i
    # s = alpha * A[i][k]
    vmovsd  (%r14,%rbp,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2   # broadcast s

    # j vector loop
    xorl    %ecx, %ecx          # j = 0
phase1_j_vec:
    cmpq    %r9, %rcx
    jge     phase1_j_scalar
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r13,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     phase1_j_vec
phase1_j_scalar:
    cmpq    %rsi, %rcx
    jge     phase1_k_inc
    vmovsd  (%r15,%rcx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r13,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rcx,8)
    incq    %rcx
    jmp     phase1_j_scalar
phase1_k_inc:
    incq    %rbp
    addq    %rsi, %r15          # advance B row pointer by nj
    jmp     phase1_k_loop

phase1_next_i:
    addq    %rsi, %r13          # next tmp row
    addq    %rdx, %r14          # next A row
    incq    %rbx
    movq    $0, %rbp            # reset k for next i
    jmp     phase1_i_loop

phase1_done:

    # Phase 2: D = beta * D + tmp * C
    movq    %rax, %rbx          # i = 0
    movq    %r8, %r13           # tmp row pointer
    movq    %r12, %r14          # D row pointer

    # compute nl & -4
    movq    %rcx, %r9
    movq    %rcx, %rbp          # save nl in rbp (will use later)
    andq    $-4, %r9            # r9 = vector limit for nl

    # broadcast beta to ymm3
    vbroadcastsd %xmm1, %ymm3

phase2_i_loop:
    cmpq    %rbx, %rax
    jge     2f
    jmp     phase2_done
2:
    # Scale D row by beta (vector + scalar)
    xorl    %ecx, %ecx          # l = 0
phase2_scale_vec:
    cmpq    %r9, %rcx
    jge     phase2_scale_scalar
    vmovupd (%r14,%rcx,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     phase2_scale_vec
phase2_scale_scalar:
    cmpq    %rbp, %rcx
    jge     phase2_scale_done
    vmovsd  (%r14,%rcx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rcx,8)
    incq    %rcx
    jmp     phase2_scale_scalar
phase2_scale_done:

    # j-loop over tmp row
    movq    %rbx, %rbp          # save i in rbp for now
    xorl    %r15d, %r15d        # j = 0
    movq    %r11, %r12          # C row pointer (will be advanced)

phase2_j_loop:
    cmpq    %rsi, %r15          # j < nj?
    jge     phase2_next_i
    # broadcast tmp[i][j]
    vmovsd  (%r13,%r15,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # l vector loop
    xorl    %ecx, %ecx          # l = 0
phase2_l_vec:
    cmpq    %r9, %rcx
    jge     phase2_l_scalar
    vmovupd (%r12,%rcx,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r14,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     phase2_l_vec
phase2_l_scalar:
    cmpq    %rbp, %rcx          # compare with nl (stored in rbp)
    jge     phase2_j_inc
    vmovsd  (%r12,%rcx,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r14,%rcx,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rcx,8)
    incq    %rcx
    jmp     phase2_l_scalar
phase2_j_inc:
    incq    %r15
    addq    %rbp, %r12          # advance C row by nl
    jmp     phase2_j_loop

phase2_next_i:
    addq    %rsi, %r13          # next tmp row
    addq    %rbp, %r14          # next D row
    incq    %rbx
    movq    %r11, %r12          # reset C to start
    jmp     phase2_i_loop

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
