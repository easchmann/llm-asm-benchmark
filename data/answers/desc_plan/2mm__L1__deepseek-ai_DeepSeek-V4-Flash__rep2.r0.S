.globl mm2

.text

mm2:
    # Prologue: save callee-saved registers and set up frame pointer
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %r12          # r12 = ni
    movq %rsi, %r13          # r13 = nj
    movq %rdx, %r14          # r14 = nk
    movq %rcx, %r15          # r15 = nl

    # Load B, C, D from stack (after pushing 5 regs + rbp)
    # At this moment: rbp points to saved rbp, then return addr,
    # then B at 16(%rbp), C at 24(%rbp), D at 32(%rbp)
    movq 16(%rbp), %r10      # r10 = B
    movq 24(%rbp), %r11      # r11 = C
    movq 32(%rbp), %rbx      # rbx = D

    # Keep alpha in xmm14, beta in xmm15
    vmovsd %xmm0, %xmm14
    vmovsd %xmm1, %xmm15

    # ------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    # for i = 0 .. ni-1
    #   for j = 0 .. nj-1 (chunks of 4)
    #     sum = 0
    #     for k = 0 .. nk-1
    #       sum += A[i][k] * B[k][j]
    #     tmp[i][j] = alpha * sum
    # ------------------------------------------------------------

    xorl %edi, %edi          # i = 0
.L_outer_i1:
    cmpq %r12, %rdi
    jge .L_done_tmp

    # Compute A_row = A + i*nk*8
    movq %rdi, %rax
    imulq %r14, %rax         # i*nk
    shlq $3, %rax            # *8
    leaq (%r9, %rax), %rsi   # rsi = A_row (also used later for k pointer)

    # Compute tmp_row = tmp + i*nj*8
    movq %rdi, %rax
    imulq %r13, %rax         # i*nj
    shlq $3, %rax            # *8
    leaq (%r8, %rax), %rcx   # rcx = tmp_row (we'll use as base for stores)

    xorl %r8d, %r8d          # j = 0  (we can't use r8 as pointer now; we'll use rsi for A)

.L_j_chunk1:
    cmpq %r13, %r8
    jge .L_j_done1

    # Check if remaining >= 4
    leaq 4(%r8), %rax
    cmpq %rax, %r13
    jl .L_j_scalar1

    # Vector chunk: j = r8 .. r8+3
    vxorpd %ymm0, %ymm0, %ymm0   # accum = 0

    # Reset k pointer for this chunk
    xorl %edi, %edi              # k = 0
    # B pointer for this chunk: B + k*nj*8 + j*8 (we'll update each k)
    # We can use rdx as a pointer that starts at B + j*8 and add nj*8 each k
    movq %r10, %rdx
    imulq $8, %r8, %rax
    addq %rax, %rdx              # rdx = B + j*8

    # rsi already points to A[i][0] ; we will move it forward each k

.L_k_loop1:
    cmpq %r14, %rdi
    jge .L_end_k1

    # Load A[i][k] and broadcast
    vbroadcastsd (%rsi), %ymm1

    # Load B[k][j..j+3]
    vmovupd (%rdx), %ymm2

    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    # Advance A pointer by 8, B pointer by nj*8
    addq $8, %rsi
    movq %r13, %rax
    shlq $3, %rax            # nj*8
    addq %rax, %rdx

    incq %rdi                # k++
    jmp .L_k_loop1

.L_end_k1:
    # Multiply by alpha (broadcast) and store
    vbroadcastsd %xmm14, %ymm1
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx, %r8, 8)   # tmp[i][j..j+3]

    addq $4, %r8
    jmp .L_j_chunk1

.L_j_scalar1:
    # Scalar remainder: for j = r8 .. nj-1
    cmpq %r13, %r8
    jge .L_j_done1

    # For each j, compute scalar dot product
    vxorpd %xmm0, %xmm0, %xmm0    # sum = 0
    xorl %edi, %edi               # k = 0
    # A pointer: base A + i*nk*8, we need to reset to A_row for each j
    # Since rsi got clobbered in previous loops, recompute A_row
    movq %r9, %rsi
    movq %r12, %rax
    # Actually we already have rsi = A_row from earlier (before vector loop we set it)
    # But after vector loop rsi may be advanced; better recompute A_row
    # Recompute A_row = A + i*nk*8
    movq %rdi, %rax               # save? No, we're in scalar loop. just recompute.
    movq %r12, %rax
    imulq %r14, %rax              # i*nk
    shlq $3, %rax
    leaq (%r9, %rax), %rsi

    # B pointer: B + k*nj*8 + j*8, compute base
    movq %r10, %rdx
    imulq $8, %r8, %rax
    addq %rax, %rdx               # B + j*8

.L_k_scalar1:
    cmpq %r14, %rdi
    jge .L_end_k_scalar1

    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    addq $8, %rsi
    movq %r13, %rax
    shlq $3, %rax
    addq %rax, %rdx

    incq %rdi
    jmp .L_k_scalar1

.L_end_k_scalar1:
    vbroadcastsd %xmm14, %xmm1
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx, %r8, 8)   # tmp[i][j]

    incq %r8
    jmp .L_j_scalar1

.L_j_done1:
    incq %rdi    # i++
    # Note: rsi has been clobbered, but we recompute A_row each iteration
    jmp .L_outer_i1

.L_done_tmp:

    # ------------------------------------------------------------
    # Phase 2: D = beta*D + tmp*C
    # for i = 0 .. ni-1
    #   for j = 0 .. nl-1 (chunks of 4)
    #     sum = 0
    #     for k = 0 .. nj-1
    #       sum += tmp[i][k] * C[k][j]
    #     D[i][j] = beta*D[i][j] + sum
    # ------------------------------------------------------------

    xorl %edi, %edi          # i = 0
.L_outer_i2:
    cmpq %r12, %rdi
    jge .L_done_all

    # Compute tmp_row = tmp + i*nj*8
    movq %rdi, %rax
    imulq %r13, %rax         # i*nj
    shlq $3, %rax            # *8
    leaq (%r8, %rax), %rsi   # rsi = tmp_row

    # Compute C_row = C + i? Actually C is nk x nl, we'll keep it simple.

    xorl %r8d, %r8d          # j = 0  (we'll use r8 for j)

.L_j_chunk2:
    cmpq %r15, %r8
    jge .L_j_done2

    # Check if remaining >= 4
    leaq 4(%r8), %rax
    cmpq %rax, %r15
    jl .L_j_scalar2

    # Vector chunk
    vxorpd %ymm0, %ymm0, %ymm0   # accum = 0

    xorl %ecx, %ecx              # k = 0
    # C pointer for this chunk: C + k*nl*8 + j*8 ; we'll update
    movq %r11, %rdx
    imulq $8, %r8, %rax
    addq %rax, %rdx              # rdx = C + j*8

    # tmp pointer for row: rsi already points to tmp[i][0]

.L_k_loop2:
    cmpq %r13, %rcx
    jge .L_end_k2

    vbroadcastsd (%rsi,%rcx,8), %ymm1   # tmp[i][k]
    vmovupd (%rdx), %ymm2               # C[k][j..j+3]

    vmulpd %ymm1, %ymm2, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    # C pointer += nl*8
    movq %r15, %rax
    shlq $3, %rax
    addq %rax, %rdx

    incq %rcx
    jmp .L_k_loop2

.L_end_k2:
    # Load D[i][j..j+3]
    movq %rdi, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%rbx, %rax), %rdx          # rdx = D_row
    vmovupd (%rdx, %r8, 8), %ymm2

    # tmp accum already in ymm0
    vbroadcastsd %xmm15, %ymm1
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%rdx, %r8, 8)   # store D

    addq $4, %r8
    jmp .L_j_chunk2

.L_j_scalar2:
    cmpq %r15, %r8
    jge .L_j_done2

    vxorpd %xmm0, %xmm0, %xmm0
    xorl %ecx, %ecx              # k = 0
    # C pointer for scalar: C + k*nl*8 + j*8
    movq %r11, %rdx
    imulq $8, %r8, %rax
    addq %rax, %rdx

.L_k_scalar2:
    cmpq %r13, %rcx
    jge .L_end_k_scalar2

    vmovsd (%rsi,%rcx,8), %xmm1   # tmp[i][k]
    vmovsd (%rdx), %xmm2          # C[k][j]
    vmulsd %xmm1, %xmm2, %xmm3
    vaddsd %xmm3, %xmm0, %xmm0

    movq %r15, %rax
    shlq $3, %rax
    addq %rax, %rdx

    incq %rcx
    jmp .L_k_scalar2

.L_end_k_scalar2:
    movq %rdi, %rax
    imulq %r15, %rax
    shlq $3, %rax
    leaq (%rbx, %rax), %rdx
    vmovsd (%rdx, %r8, 8), %xmm2
    vbroadcastsd %xmm15, %xmm1
    vmulsd %xmm1, %xmm2, %xmm2
    vaddsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx, %r8, 8)

    incq %r8
    jmp .L_j_scalar2

.L_j_done2:
    incq %rdi
    jmp .L_outer_i2

.L_done_all:

    # Epilogue: restore callee-saved registers, vzeroupper, return
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
