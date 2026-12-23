.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments: B, C, D (after 48 bytes of pushes)
    movq 56(%rsp), %r10    # B
    movq 64(%rsp), %r11    # C
    movq 72(%rsp), %r12    # D

    # Registers on entry:
    # %rdi = ni, %rsi = nj, %rdx = nk, %rcx = nl
    # %xmm0 = alpha, %xmm1 = beta
    # %r8 = tmp, %r9 = A

    # Broadcast beta to %ymm3 for phase 2
    vbroadcastsd %xmm1, %ymm3

    # Phase 1: tmp = alpha * A * B
    # Initialize row pointers
    movq %r8, %r13          # tmp row pointer
    movq %r9, %r14          # A row pointer
    # nj_rounded = nj & -4
    movq %rsi, %r9
    andq $-4, %r9

    # Zero vector register for clearing tmp
    vxorpd %ymm4, %ymm4, %ymm4

    # Outer loop over i (rows of tmp and A)
    xorq %rbx, %rbx         # i = 0
.phase1_outer_loop:
    # Zero tmp row i (length nj)
    testq %r9, %r9
    jz .phase1_zero_scalar
    xorq %rax, %rax         # j = 0
.phase1_zero_vec:
    vmovupd %ymm4, (%r13, %rax, 8)
    addq $4, %rax
    cmpq %r9, %rax
    jne .phase1_zero_vec
.phase1_zero_scalar:
    movq %r9, %rax
    cmpq %rsi, %rax
    jge .phase1_zero_done
.phase1_zero_scalar_loop:
    vxorpd %xmm5, %xmm5, %xmm5
    vmovsd %xmm5, (%r13, %rax, 8)
    incq %rax
    cmpq %rsi, %rax
    jne .phase1_zero_scalar_loop
.phase1_zero_done:

    # Middle loop over k (columns of A / rows of B)
    xorq %rbp, %rbp         # k = 0
    movq %r10, %r15         # B row pointer = B base
.phase1_middle_loop:
    # Load A[i][k], multiply by alpha, broadcast
    vmovsd (%r14, %rbp, 8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Inner loop over j (vector part, step 4)
    testq %r9, %r9
    jz .phase1_inner_scalar
    xorq %rax, %rax         # j = 0
.phase1_inner_vec:
    vmovupd (%r15, %rax, 8), %ymm4      # B[k][j:j+3]
    vmovupd (%r13, %rax, 8), %ymm5      # tmp[i][j:j+3]
    vmulpd %ymm2, %ymm4, %ymm4          # %ymm4 = s * B[k][j:j+3]
    vaddpd %ymm4, %ymm5, %ymm5          # tmp += s * B
    vmovupd %ymm5, (%r13, %rax, 8)
    addq $4, %rax
    cmpq %r9, %rax
    jne .phase1_inner_vec

.phase1_inner_scalar:
    # Scalar tail for j
    movq %r9, %rax
    cmpq %rsi, %rax
    jge .phase1_inner_done
.phase1_inner_scalar_loop:
    vmovsd (%r15, %rax, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r13, %rax, 8), %xmm4, %xmm4
    vmovsd %xmm4, (%r13, %rax, 8)
    incq %rax
    cmpq %rsi, %rax
    jne .phase1_inner_scalar_loop
.phase1_inner_done:

    # Next k
    incq %rbp
    cmpq %rdx, %rbp
    jne .phase1_middle_loop_continue
    jmp .phase1_outer_loop_continue
.phase1_middle_loop_continue:
    leaq (%r15, %rsi, 8), %r15    # advance B row pointer by nj*8
    jmp .phase1_middle_loop

.phase1_outer_loop_continue:
    leaq (%r13, %rsi, 8), %r13    # advance tmp row pointer by nj*8
    leaq (%r14, %rdx, 8), %r14    # advance A row pointer by nk*8
    incq %rbx
    cmpq %rdi, %rbx
    jne .phase1_outer_loop

    # Phase 2: D = beta * D + tmp * C
    # Reset tmp row pointer to base, D row pointer to D base
    movq %r8, %r13
    movq %r12, %r14
    # nl_rounded = nl & -4
    movq %rcx, %r9
    andq $-4, %r9

    xorq %rbx, %rbx         # i = 0
.phase2_outer_loop:
    # Scale D row i by beta
    testq %r9, %r9
    jz .phase2_scale_scalar
    xorq %rax, %rax         # l = 0
.phase2_scale_vec:
    vmovupd (%r14, %rax, 8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14, %rax, 8)
    addq $4, %rax
    cmpq %r9, %rax
    jne .phase2_scale_vec
.phase2_scale_scalar:
    movq %r9, %rax
    cmpq %rcx, %rax
    jge .phase2_scale_done
.phase2_scale_scalar_loop:
    vmovsd (%r14, %rax, 8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14, %rax, 8)
    incq %rax
    cmpq %rcx, %rax
    jne .phase2_scale_scalar_loop
.phase2_scale_done:

    # Middle loop over j (rows of tmp and C)
    xorq %rbp, %rbp         # j = 0
    movq %r11, %r15         # C row pointer = C base
.phase2_middle_loop:
    # Load tmp[i][j], broadcast
    vmovsd (%r13, %rbp, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Inner loop over l (vector part, step 4)
    testq %r9, %r9
    jz .phase2_inner_scalar
    xorq %rax, %rax         # l = 0
.phase2_inner_vec:
    vmovupd (%r15, %rax, 8), %ymm4      # C[j][l:l+3]
    vmovupd (%r14, %rax, 8), %ymm5      # D[i][l:l+3]
    vmulpd %ymm2, %ymm4, %ymm4          # %ymm4 = tmp[i][j] * C[j][l:l+3]
    vaddpd %ymm4, %ymm5, %ymm5          # D += tmp * C
    vmovupd %ymm5, (%r14, %rax, 8)
    addq $4, %rax
    cmpq %r9, %rax
    jne .phase2_inner_vec

.phase2_inner_scalar:
    # Scalar tail for l
    movq %r9, %rax
    cmpq %rcx, %rax
    jge .phase2_inner_done
.phase2_inner_scalar_loop:
    vmovsd (%r15, %rax, 8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r14, %rax, 8), %xmm4, %xmm4
    vmovsd %xmm4, (%r14, %rax, 8)
    incq %rax
    cmpq %rcx, %rax
    jne .phase2_inner_scalar_loop
.phase2_inner_done:

    # Next j
    incq %rbp
    cmpq %rsi, %rbp
    jne .phase2_middle_loop_continue
    jmp .phase2_outer_loop_continue
.phase2_middle_loop_continue:
    leaq (%r15, %rcx, 8), %r15    # advance C row pointer by nl*8
    jmp .phase2_middle_loop

.phase2_outer_loop_continue:
    leaq (%r13, %rsi, 8), %r13    # advance tmp row pointer by nj*8
    leaq (%r14, %rcx, 8), %r14    # advance D row pointer by nl*8
    incq %rbx
    cmpq %rdi, %rbx
    jne .phase2_outer_loop

    # Epilogue
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size mm2, .-mm2
