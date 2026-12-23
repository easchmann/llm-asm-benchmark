.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Allocate space for tmp and nl (16 bytes)
    subq    $16, %rsp
    movq    %r8, 0(%rsp)        # save tmp
    movq    %rcx, 8(%rsp)       # save nl

    # Load B, C, D from stack (offsets after pushes and subq)
    movq    72(%rsp), %r10      # B
    movq    80(%rsp), %r11      # C
    movq    88(%rsp), %r12      # D

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm2   # ymm2 = alpha
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta

    # ---------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # Registers:
    #   rdi = ni, rsi = nj, rdx = nk
    #   r9  = vec_iter_j = (nj & -4) >> 2
    #   r10 = nj * 8 (row stride for tmp and B)
    #   r11 = B base
    #   r12 = D base (unused in phase1)
    #   r13 = tmp row pointer
    #   r14 = A row pointer
    #   rbx = i
    #   rbp = k
    #   r15 = B row pointer (current row base)
    #   rax, r8, rcx used as temporaries
    # ---------------------------------------------------------

    # Compute nj*8 and vec_iter_j
    movq    %rsi, %r10
    salq    $3, %r10            # r10 = nj * 8
    movq    %rsi, %rax
    andq    $-4, %rax
    shrq    $2, %rax
    movq    %rax, %r9           # r9 = vec_iter_j

    # A base is in r9 (from calling convention), move to r14
    movq    %r9, %r14           # r14 = A base (r9 will be overwritten with vec_iter_j)
    # tmp base from stack
    movq    0(%rsp), %r13       # r13 = tmp base
    # B base already in r11
    xorq    %rbx, %rbx          # i = 0

.phase1_i_loop:
    cmpq    %rdi, %rbx
    jge     .phase1_done

    # Zero tmp row i (r13 points to row start)
    movq    %r13, %r8           # r8 = temp pointer for zeroing
    vxorpd  %ymm4, %ymm4, %ymm4
    movq    %r9, %rax           # vector iteration count
    testq   %rax, %rax
    jz      2f
    .p2align 4
1:  vmovupd %ymm4, (%r8)
    addq    $32, %r8
    decq    %rax
    jnz     1b
2:  # scalar tail
    movq    %rsi, %rax          # nj
    subq    %r9, %rax
    salq    $2, %rax            # (vec_iter_j * 4)
    subq    %rax, %rsi          # rsi = nj - vec_iter_j*4 (but we need nj later, so better use another reg)
    # Actually, we need nj later for scalar tail count. Let's compute scalar count directly:
    movq    %rsi, %rax          # nj
    movq    %r9, %rcx
    salq    $2, %rcx            # vec_iter_j * 4
    subq    %rcx, %rax          # rax = scalar count
    testq   %rax, %rax
    jz      4f
    vxorpd  %xmm4, %xmm4, %xmm4
    .p2align 4
3:  vmovsd  %xmm4, (%r8)
    addq    $8, %r8
    decq    %rax
    jnz     3b
4:

    # k loop
    xorq    %rbp, %rbp          # k = 0
    movq    %r11, %r15          # r15 = B_row = B base

.phase1_k_loop:
    cmpq    %rdx, %rbp
    jge     .phase1_k_done

    # Load A[i][k] and compute s = alpha * A[i][k] (broadcast)
    vmovsd  (%r14, %rbp, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4     # ymm4 = s broadcast

    # Inner j loop (vector)
    movq    %r13, %rax          # tmp_ptr = start of tmp row
    movq    %r15, %rcx          # B_ptr = start of B row
    movq    %r9, %r8            # vector iteration count
    testq   %r8, %r8
    jz      .phase1_j_scalar
    .p2align 4
.phase1_j_vec_loop:
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  (%rax), %ymm5, %ymm5
    vmovupd %ymm5, (%rax)
    addq    $32, %rax
    addq    $32, %rcx
    decq    %r8
    jnz     .phase1_j_vec_loop

.phase1_j_scalar:
    # scalar count = nj - vec_iter_j*4
    movq    %rsi, %r8           # nj
    movq    %r9, %rax
    salq    $2, %rax
    subq    %rax, %r8           # r8 = scalar count
    testq   %r8, %r8
    jz      .phase1_k_next
    .p2align 4
.phase1_j_scalar_loop:
    vmovsd  (%rcx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  (%rax), %xmm5, %xmm5
    vmovsd  %xmm5, (%rax)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %r8
    jnz     .phase1_j_scalar_loop

.phase1_k_next:
    incq    %rbp
    addq    %r10, %r15          # advance B_row by nj*8
    jmp     .phase1_k_loop

.phase1_k_done:
    # Advance to next row of tmp and A
    addq    %r10, %r13          # tmp_row += nj*8
    leaq    (%r14, %rdx, 8), %r14   # A_row += nk*8 (rdx = nk)
    incq    %rbx
    jmp     .phase1_i_loop

.phase1_done:
    # ---------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # Registers:
    #   rdi = ni, rsi = nj
    #   r9  = vec_iter_l = (nl & -4) >> 2
    #   r10 = nl * 8 (row stride for D and C)
    #   r11 = C base
    #   r12 = D base
    #   r13 = tmp row pointer
    #   r14 = D row pointer
    #   rbx = i
    #   rbp = j
    #   r15 = C row pointer (current row base)
    #   rdx = nj * 8 (stride for tmp rows)
    #   rax, r8, rcx used as temporaries
    # ---------------------------------------------------------

    # Reload tmp base and nl
    movq    0(%rsp), %r13       # r13 = tmp base
    movq    8(%rsp), %rcx       # rcx = nl
    movq    80(%rsp), %r11      # r11 = C base (reload)
    # r12 = D base already

    # Compute nl*8 and vec_iter_l
    movq    %rcx, %r10
    salq    $3, %r10            # r10 = nl * 8
    movq    %rcx, %rax
    andq    $-4, %rax
    shrq    $2, %rax
    movq    %rax, %r9           # r9 = vec_iter_l

    # Compute nj*8 (for advancing tmp row)
    movq    %rsi, %rdx
    salq    $3, %rdx            # rdx = nj * 8

    # Initialize row pointers
    movq    %r12, %r14          # r14 = D_row_start
    # r13 = tmp_row_start
    xorq    %rbx, %rbx          # i = 0

.phase2_i_loop:
    cmpq    %rdi, %rbx
    jge     .phase2_done

    # Scale D row by beta (use r8 as temp pointer)
    movq    %r14, %r8
    # Vector scale
    movq    %r9, %rax
    testq   %rax, %rax
    jz      6f
    .p2align 4
5:  vmovupd (%r8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r8)
    addq    $32, %r8
    decq    %rax
    jnz     5b
6:  # Scalar scale
    movq    %rcx, %rax          # nl
    movq    %r9, %rcx
    salq    $2, %rcx            # vec_iter_l * 4
    subq    %rcx, %rax          # rax = scalar count
    testq   %rax, %rax
    jz      8f
    .p2align 4
7:  vmovsd  (%r8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8)
    addq    $8, %r8
    decq    %rax
    jnz     7b
8:

    # Accumulation: tmp * C
    xorq    %rbp, %rbp          # j = 0
    movq    %r11, %r15          # r15 = C_row = C base (row 0)

.phase2_j_loop:
    cmpq    %rsi, %rbp
    jge     .phase2_j_done

    # Load tmp[i][j] and broadcast
    vmovsd  (%r13, %rbp, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # D_ptr = D_row_start
    movq    %r14, %r8

    # Inner l loop (vector)
    movq    %r9, %rax
    testq   %rax, %rax
    jz      .phase2_l_scalar
    # Use rcx as advancing pointer for C row
    movq    %r15, %rcx
    .p2align 4
.phase2_l_vec_loop:
    vmovupd (%rcx), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  (%r8), %ymm5, %ymm5
    vmovupd %ymm5, (%r8)
    addq    $32, %r8
    addq    $32, %rcx
    decq    %rax
    jnz     .phase2_l_vec_loop

.phase2_l_scalar:
    # scalar count = nl - vec_iter_l*4
    movq    8(%rsp), %rax       # nl (from stack)
    movq    %r9, %rcx
    salq    $2, %rcx
    subq    %rcx, %rax          # rax = scalar count
    testq   %rax, %rax
    jz      .phase2_j_next
    # rcx already advanced to end of vector part? Actually we need to start from where vector left off.
    # But we used rcx as advancing pointer in vector loop, so it's already at the correct position.
    # If vector loop was skipped, rcx = r15 (start of row). So we can use rcx.
    .p2align 4
.phase2_l_scalar_loop:
    vmovsd  (%rcx), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  (%r8), %xmm5, %xmm5
    vmovsd  %xmm5, (%r8)
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rax
    jnz     .phase2_l_scalar_loop

.phase2_j_next:
    incq    %rbp
    addq    %r10, %r15          # advance C_row to next row (nl*8)
    jmp     .phase2_j_loop

.phase2_j_done:
    # Advance row pointers for next i
    addq    %r10, %r14          # D_row_start += nl*8
    addq    %rdx, %r13          # tmp_row_start += nj*8
    incq    %rbx
    jmp     .phase2_i_loop

.phase2_done:
    # Epilogue
    vzeroupper
    addq    $16, %rsp           # deallocate tmp/nl save area
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
