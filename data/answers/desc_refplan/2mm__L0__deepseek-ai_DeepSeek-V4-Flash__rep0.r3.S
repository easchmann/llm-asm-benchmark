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

    # ---- Phase 1: tmp = alpha * A * B ----
    xorl %ebx, %ebx         # i = 0
    movq %r8, %r13          # r13 = tmp row pointer (row 0)
    movq %r9, %r14          # r14 = A row pointer (row 0)

.L1_outer:
    cmpq %rdi, %rbx         # i < ni?
    jae .L1_done

    # Zero the tmp row (length nj)
    movq %rsi, %rax         # rax = nj
    shrq $2, %rax           # number of vector chunks (nj/4)
    xorl %ecx, %ecx         # vector index counter

.L1_zero_vec:
    cmpq %rax, %rcx
    jae .L1_zero_tail_prep
    vxorps %ymm4, %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rcx,32)
    incq %rcx
    jmp .L1_zero_vec

.L1_zero_tail_prep:
    movq %rsi, %rax
    andq $3, %rax           # remainder (nj % 4)
    xorl %ecx, %ecx         # tail index counter

.L1_zero_tail:
    cmpq %rax, %rcx
    jae .L1_zero_done
    leaq (%r13,%rcx,8), %r15
    xorps %xmm5, %xmm5
    movsd %xmm5, (%r15)
    incq %rcx
    jmp .L1_zero_tail

.L1_zero_done:

    # Now loop over k: for k=0..nk-1, tmp[i][j] += alpha*A[i][k]*B[k][j]
    xorl %ebp, %ebp         # k = 0
    movq %r10, %r15         # r15 = B row pointer (row 0)

.L1_kloop:
    cmpq %rdx, %rbp         # k < nk?
    jae .L1_next_i

    # s = alpha * A[i][k]
    movsd (%r14,%rbp,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector loop over j
    movq %rsi, %rax
    shrq $2, %rax
    xorl %ecx, %ecx

.L1_vec:
    cmpq %rax, %rcx
    jae .L1_tail_prep
    vmovups (%r15,%rcx,32), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovups (%r13,%rcx,32), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%r13,%rcx,32)
    incq %rcx
    jmp .L1_vec

.L1_tail_prep:
    movq %rsi, %rax
    andq $3, %rax
    xorl %ecx, %ecx

.L1_tail:
    cmpq %rax, %rcx
    jae .L1_k_next

    movsd (%r15,%rcx,8), %xmm4
    mulsd %xmm2, %xmm4
    movsd (%r13,%rcx,8), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r13,%rcx,8)
    incq %rcx
    jmp .L1_tail

.L1_k_next:
    addq %rsi, %r15         # advance B row pointer (next k row)
    incq %rbp
    jmp .L1_kloop

.L1_next_i:
    addq %rsi, %r13         # advance tmp row pointer
    addq %rdx, %r14         # advance A row pointer by nk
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
    shrq $2, %rax
    xorl %ebp, %ebp
    vbroadcastsd %xmm1, %ymm3

.L2_scale_vec:
    cmpq %rax, %rbp
    jae .L2_scale_tail_prep
    vmovups (%r14,%rbp,32), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovups %ymm4, (%r14,%rbp,32)
    incq %rbp
    jmp .L2_scale_vec

.L2_scale_tail_prep:
    movq %rcx, %rax
    andq $3, %rax
    xorl %ebp, %ebp

.L2_scale_tail:
    cmpq %rax, %rbp
    jae .L2_scale_done
    movsd (%r14,%rbp,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%rbp,8)
    incq %rbp
    jmp .L2_scale_tail

.L2_scale_done:

    # For each j: tmp[i][j] * C[j][l] added to D[i][l]
    xorl %ebp, %ebp         # j = 0
.L2_jloop:
    cmpq %rsi, %rbp         # j < nj?
    jae .L2_next_i

    # broadcast tmp[i][j]
    movsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Vector over l
    movq %rcx, %rax         # nl
    shrq $2, %rax
    xorl %r15d, %r15d

    # Precompute C row offset: j * nl
    movq %rbp, %r8
    imulq %rcx, %r8

.L2_vec:
    cmpq %rax, %r15
    jae .L2_tail_prep

    # C[j][l] = C + (j*nl + l)*8
    leaq (%r11,%r8,8), %r9
    leaq (%r9,%r15,32), %r9
    vmovups (%r9), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4

    # D[i][l] address
    leaq (%r14,%r15,32), %r9
    vmovups (%r9), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovups %ymm5, (%r9)
    incq %r15
    jmp .L2_vec

.L2_tail_prep:
    movq %rcx, %rax
    andq $3, %rax
    xorl %r15d, %r15d

.L2_tail:
    cmpq %rax, %r15
    jae .L2_j_next

    # C[j][l] scalar
    leaq (%r11,%r8,8), %r9
    leaq (%r9,%r15,8), %r9
    movsd (%r9), %xmm4
    mulsd %xmm2, %xmm4

    # D[i][l] scalar
    leaq (%r14,%r15,8), %r9
    movsd (%r9), %xmm5
    addsd %xmm4, %xmm5
    movsd %xmm5, (%r9)
    incq %r15
    jmp .L2_tail

.L2_j_next:
    incq %rbp
    jmp .L2_jloop

.L2_next_i:
    addq %rsi, %r13         # tmp row advance
    addq %rcx, %r14         # D row advance by nl
    incq %rbx
    jmp .L2_outer

.L2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size mm2, .-mm2
