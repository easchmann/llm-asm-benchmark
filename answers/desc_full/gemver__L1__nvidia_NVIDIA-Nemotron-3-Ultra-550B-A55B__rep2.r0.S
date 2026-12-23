.section .text
.globl gemver
.type gemver, @function
gemver:
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments: w, x, y, z
    movq 16(%rbp), %r10   # w
    movq 24(%rbp), %r11   # x
    movq 32(%rbp), %r12   # y
    movq 40(%rbp), %r13   # z

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd %xmm0, %ymm14   # alpha
    vbroadcastsd %xmm1, %ymm15   # beta

    # n is in %rdi (keep it there)

    # Phase 1: A += u1 * v1^T + u2 * v2^T
    movq %rdi, %r10
    andq $-4, %r10        # n_vec = n & ~3

    xorq %rbx, %rbx       # i = 0
.phase1_loop_i:
    cmpq %rbx, %rdi
    jge .phase1_done

    # row_base = A + i * n * 8
    movq %rbx, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %r15   # %r15 = row_base

    # Broadcast u1[i] and u2[i]
    vmovsd (%rdx,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0
    vmovsd (%r8,%rbx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    xorq %rax, %rax       # j = 0
.phase1_loop_j_vec:
    cmpq %rax, %r10
    jge .phase1_loop_j_scalar

    vmovupd (%rcx,%rax,8), %ymm2   # v1[j:j+3]
    vmovupd (%r9,%rax,8), %ymm3    # v2[j:j+3]
    vmovupd (%r15,%rax,8), %ymm4   # A[i][j:j+3]

    vmulpd %ymm0, %ymm2, %ymm5
    vmulpd %ymm1, %ymm3, %ymm2
    vaddpd %ymm2, %ymm5, %ymm5
    vaddpd %ymm4, %ymm5, %ymm4

    vmovupd %ymm4, (%r15,%rax,8)

    addq $4, %rax
    jmp .phase1_loop_j_vec

.phase1_loop_j_scalar:
    cmpq %rax, %rdi
    jge .phase1_next_i

    vmovsd (%rcx,%rax,8), %xmm2
    vmovsd (%r9,%rax,8), %xmm3
    vmovsd (%r15,%rax,8), %xmm4

    vmulsd %xmm0, %xmm2, %xmm5
    vmulsd %xmm1, %xmm3, %xmm2
    vaddsd %xmm2, %xmm5, %xmm5
    vaddsd %xmm4, %xmm5, %xmm4

    vmovsd %xmm4, (%r15,%rax,8)

    incq %rax
    jmp .phase1_loop_j_scalar

.phase1_next_i:
    incq %rbx
    jmp .phase1_loop_i

.phase1_done:

    # Phase 2: x += beta * A^T * y
    movq 24(%rbp), %r11   # reload x
    movq %rdi, %r10
    andq $-4, %r10        # n_vec

    xorq %rbx, %rbx       # j = 0
.phase2_loop_j:
    cmpq %rbx, %rdi
    jge .phase2_done

    vmovsd (%r12,%rbx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = y[j]
    vmulpd %ymm15, %ymm0, %ymm0   # ymm0 = beta * y[j]

    movq %rbx, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %r15      # row_base = A + j*n*8

    xorq %rax, %rax       # i = 0
.phase2_loop_i_vec:
    cmpq %rax, %r10
    jge .phase2_loop_i_scalar

    vmovupd (%r11,%rax,8), %ymm1   # x[i:i+3]
    vmovupd (%r15,%rax,8), %ymm2   # A[j][i:i+3]

    vmulpd %ymm0, %ymm2, %ymm2
    vaddpd %ymm2, %ymm1, %ymm1

    vmovupd %ymm1, (%r11,%rax,8)

    addq $4, %rax
    jmp .phase2_loop_i_vec

.phase2_loop_i_scalar:
    cmpq %rax, %rdi
    jge .phase2_next_j

    vmovsd (%r11,%rax,8), %xmm1
    vmovsd (%r15,%rax,8), %xmm2
    # %xmm0 holds beta*y[j] (low 64 bits of %ymm0)
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r11,%rax,8)

    incq %rax
    jmp .phase2_loop_i_scalar

.phase2_next_j:
    incq %rbx
    jmp .phase2_loop_j

.phase2_done:

    # Phase 3: x += z
    movq %rdi, %r10
    andq $-4, %r10        # n_vec
    xorq %rax, %rax
.phase3_loop_vec:
    cmpq %rax, %r10
    jge .phase3_loop_scalar
    vmovupd (%r11,%rax,8), %ymm0
    vmovupd (%r13,%rax,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rax,8)
    addq $4, %rax
    jmp .phase3_loop_vec

.phase3_loop_scalar:
    cmpq %rax, %rdi
    jge .phase3_done
    vmovsd (%r11,%rax,8), %xmm0
    vmovsd (%r13,%rax,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r11,%rax,8)
    incq %rax
    jmp .phase3_loop_scalar

.phase3_done:

    # Phase 4: w += alpha * A * x
    movq 16(%rbp), %r10   # reload w
    movq %rdi, %r14
    andq $-4, %r14        # n_vec

    xorq %rbx, %rbx       # i = 0
.phase4_loop_i:
    cmpq %rbx, %rdi
    jge .phase4_done

    vxorpd %ymm0, %ymm0, %ymm0   # accumulator = 0

    movq %rbx, %rax
    imulq %rdi, %rax
    leaq (%rsi,%rax,8), %r15      # row_base = A + i*n*8

    xorq %rax, %rax       # j = 0
.phase4_loop_j_vec:
    cmpq %rax, %r14
    jge .phase4_loop_j_scalar

    vmovupd (%r15,%rax,8), %ymm1   # A[i][j:j+3]
    vmovupd (%r11,%rax,8), %ymm2   # x[j:j+3]

    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %rax
    jmp .phase4_loop_j_vec

.phase4_loop_j_scalar:
    cmpq %rax, %rdi
    jge .phase4_horizontal_add

    vmovsd (%r15,%rax,8), %xmm1
    vmovsd (%r11,%rax,8), %xmm2
    vmulsd %xmm1, %xmm2, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # add to low lane of ymm0

    incq %rax
    jmp .phase4_loop_j_scalar

.phase4_horizontal_add:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Multiply by alpha
    vmovsd %xmm14, %xmm1   # alpha scalar
    vmulsd %xmm1, %xmm0, %xmm0
    # Add to w[i]
    vmovsd (%r10,%rbx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rbx,8)

    incq %rbx
    jmp .phase4_loop_i

.phase4_done:

    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
