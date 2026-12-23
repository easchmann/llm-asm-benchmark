.globl mm2
.type mm2, @function
mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Save callee-saved xmm registers (if needed)
    # (We won't modify alpha/beta, so no need to preserve them)

    # ---- Phase 1: tmp = alpha * A * B ----
    xorl %ebx, %ebx         # i = 0
    movq %r8, %r13          # r13 = tmp row pointer (row 0)
    movq %r9, %r14          # r14 = A row pointer (row 0)

.L1_outer:
    cmpq %rdi, %rbx         # i < ni?
    jae .L1_done

    # Zero the tmp row (length nj)
    movq %rsi, %rax         # rax = nj (length)
    shrl $2, %eax           # number of vector chunks (nj/4)
    xorl %ecx, %ecx         # vector index counter

.L1_zero_vec:
    cmpl %eax, %ecx
    jae .L1_zero_tail_prep
    vxorps %ymm4, %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rcx,32)
    incl %ecx
    jmp .L1_zero_vec

.L1_zero_tail_prep:
    movq %rsi, %rax         # rax = nj
    andl $3, %eax           # remainder (nj % 4)
    xorl %ecx, %ecx         # tail index counter

.L1_zero_tail:
    cmpl %eax, %ecx
    jae .L1_zero_done
    movq %rsi, %rdx         # nj
    subq %rcx, %rdx         # nj - tail_count
    leaq (%r13,%rdx,8), %r15 # address of tail position
    xorps %xmm5, %xmm5
    movsd %xmm5, (%r15)
    incl %ecx
    jmp .L1_zero_tail

.L1_zero_done:

    # Now loop over k: for k=0..nk-1, tmp[i][j] += alpha*A[i][k]*B[k][j]
    xorl %ebp, %ebp         # k = 0
    movq %r10, %r15         # r15 = B row pointer (row 0)

.L1_kloop:
    cmpq %rdx, %rbp         # k < nk?
    jae .L1_next_i

    # s = alpha * A[i][k]
    movq %r14, %rax         # A row
    leaq (%rax,%rbp,8), %rax # &A[i][k]
    movsd (%rax), %xmm2     # A[i][k]
    mulsd %xmm0, %xmm2      # alpha * A[i][k]
    vbroadcastsd %xmm2, %ymm2  # broadcast

    # Vector loop over j: result = tmp + s*B[k][j]
    movq %rsi, %rax         # nj
    shrl $2, %eax           # vector chunks
    xorl %ecx, %ecx         # vector counter

.L1_vec:
    cmpl %eax, %ecx
    jae .L1_tail_prep
    vmovups (%r15,%rcx,32), %ymm4   # B[k][j:j+3]
    vmulpd %ymm2, %ymm4, %ymm4      # s * B
    vmovups (%r13,%rcx,32), %ymm5   # tmp row
    vaddpd %ymm4, %ymm5, %ymm5      # tmp += s*B
    vmovups %ymm5, (%r13,%rcx,32)
    incl %ecx
    jmp .L1_vec

.L1_tail_prep:
    movq %rsi, %rax         # nj
    andl $3, %eax           # tail count

.L1_tail:
    cmpl %eax, %ecx
    jae .L1_k_next

    # compute index: j = ecx*4 + tail_off
    # we use rdx temporarily for loop counter, but rdx is nk; we already saved it? 
    # We'll use r12 for loop counter since it's free now? No, r12 is D.
    # Instead use r8? No, r8 tmp. Use r9? Now r9 holds A, already copied.
    # Use rbx? careful with i.
    # Simpler: compute address directly.
    movq %rsi, %rax         # nj
    subq %rcx, %rax         # nj - tail_index
    leaq (%r15,%rcx,8), %r8 # B[k][j] address (use r8 temporarily)
    movsd (%r8), %xmm4
    mulsd %xmm2, %xmm4
    leaq (%r13,%rcx,8), %r9 # tmp address
    movsd (%r9), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r9)
    incl %ecx
    jmp .L1_tail

.L1_k_next:
    addq $8, %r14           # advance A row ptr (next column)
    addq %rsi, %r15         # advance B row ptr (next k row)
    incq %rbp
    jmp .L1_kloop

.L1_next_i:
    addq %rsi, %r13         # advance tmp row pointer
    addq %rdx, %r14         # advance A row ptr by nk
    movq %r10, %r15         # reset B row pointer for next i
    incq %rbx
    jmp .L1_outer

.L1_done:

    # ---- Phase 2: D = beta * D + tmp * C ----
    xorl %ebx, %ebx         # i = 0
    movq %r8, %r13          # r13 = row of tmp
    movq %r12, %r14         # r14 = row of D

.L2_outer:
    cmpq %rdi, %rbx         # i < ni?
    jae .L2_done

    # Scale D row by beta
    movq %rcx, %rax         # nl
    shrl $2, %eax           # vector chunks
    xorl %ebp, %ebp         # vector counter

.L2_scale_vec:
    cmpl %eax, %ebp
    jae .L2_scale_tail_prep
    vmovups (%r14,%rbp,32), %ymm4
    vbroadcastsd %xmm1, %ymm3
    vmulpd %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rbp,32)
    incl %ebp
    jmp .L2_scale_vec

.L2_scale_tail_prep:
    movq %rcx, %rax
    andl $3, %eax
    xorl %ebp, %ebp

.L2_scale_tail:
    cmpl %eax, %ebp
    jae .L2_scale_done
    movq %rcx, %rdx
    subq %rbp, %rdx
    leaq (%r14,%rdx,8), %r15
    movsd (%r15), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r15)
    incl %ebp
    jmp .L2_scale_tail

.L2_scale_done:

    # For each j: tmp[i][j] * C[j][l] added to D[i][l]
    xorl %ebp, %ebp         # j = 0
.L2_jloop:
    cmpq %rsi, %rbp         # j < nj?
    jae .L2_next_i

    # broadcast tmp[i][j]
    movq %r13, %rax         # tmp row
    leaq (%rax,%rbp,8), %rax # &tmp[i][j]
    movsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector over l
    movq %rcx, %rax         # nl
    shrl $2, %eax
    xorl %r15d, %r15d       # l counter

.L2_vec:
    cmpl %eax, %r15d
    jae .L2_tail_prep
    movq %r11, %rdx         # C row pointer
    leaq (%rdx,%rbp,8), %rdx # C[j][l] address offset
    shlq $5, %r15d?         # Actually use scaled offset
    # Simpler: use separate pointer
    movq %r11, %r8          # C base
    imulq %rbp, %r8         # C[j][l] start
    addq %r15, %r8          # can't use r15 as index, use rax
    # Let's do: address = C + j*nl*8 + l*8
    movq %r11, %r8
    movq %rbp, %r9
    imulq %rcx, %r9
    leaq (%r8,%r9,8), %r8   # C + j*nl*8
    leaq (%r8,%r15,32), %r8 # + l*8*4
    vmovups (%r8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    movq %r14, %r9
    leaq (%r9,%r15,32), %r9
    vmovups (%r9), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%r9)
    incl %r15d
    jmp .L2_vec

.L2_tail_prep:
    movq %rcx, %rax
    andl $3, %eax
    xorl %r15d, %r15d

.L2_tail:
    cmpl %eax, %r15d
    jae .L2_j_next

    movq %r11, %r8
    movq %rbp, %r9
    imulq %rcx, %r9
    leaq (%r8,%r9,8), %r8   # C[j][0]
    leaq (%r8,%r15,8), %r8  # C[j][l]
    movsd (%r8), %xmm4
    mulsd %xmm2, %xmm4
    movq %r14, %r9
    leaq (%r9,%r15,8), %r9
    movsd (%r9), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r9)
    incl %r15d
    jmp .L2_tail

.L2_j_next:
    addq $8, %rbp           # advance j
    # r15 (C row pointer) already handled via index, so just increment j
    jmp .L2_jloop

.L2_next_i:
    addq %rsi, %r13         # tmp row advance
    addq %rcx, %r14         # D row advance by nl
    incq %rbx
    jmp .L2_outer

.L2_done:

    # Restore callee-saved registers
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
