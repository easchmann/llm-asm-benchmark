    .text
    .globl mm2
    .type mm2, @function

mm2:
    # save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # load arguments into stable registers
    movq %rdi, %r15          # ni
    movq %rsi, %rbx          # nj
    movq %rdx, %r8           # nk
    movq %rcx, %r9           # nl

    # load stack pointers
    movq 72(%rsp), %r10      # tmp
    movq 80(%rsp), %r11      # A
    movq 88(%rsp), %r12      # B
    movq 96(%rsp), %r13      # C
    movq 104(%rsp), %r14     # D

    # keep scalar alpha/beta in xmm14/xmm15 (caller-saved, but we won't use them for accumulators)
    vmovsd %xmm0, %xmm14
    vmovsd %xmm1, %xmm15

    # broadcast alpha/beta into ymm8/ymm9 for vector phases
    vbroadcastsd %xmm0, %ymm8
    vbroadcastsd %xmm1, %ymm9

    # ===================== PHASE 1: tmp = alpha * A * B =====================
    xorq %rbp, %rbp           # i = 0
.L1_outer_i:
    cmpq %r15, %rbp
    jge .L1_done_i

    # vector j loop : j = 0 .. nj-4 step 4
    xorq %rcx, %rcx           # j = 0
    leaq -4(%rbx), %rax       # nj-4 (max vector j)
.L1_vec_j:
    cmpq %rax, %rcx
    jg  .L1_scalar_j_start    # if j > nj-4, scalar remainder

    # compute &tmp[i][j]
    movq %rbp, %rdi
    imulq %rbx, %rdi
    addq %rcx, %rdi
    leaq (%r10,%rdi,8), %rsi

    # zero vector accumulator
    vxorpd %ymm0, %ymm0, %ymm0

    # k loop
    xorq %rdx, %rdx           # k = 0
.L1_vec_k:
    cmpq %r8, %rdx
    jge .L1_vec_k_end

    # A[i][k]
    movq %rbp, %rdi
    imulq %r8, %rdi
    addq %rdx, %rdi
    vmovsd (%r11,%rdi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # B[k][j..j+3]
    movq %rdx, %rdi
    imulq %rbx, %rdi
    addq %rcx, %rdi
    vmovupd (%r12,%rdi,8), %ymm5

    # acc += alpha * A[i][k] * B[k][j..j+3]
    vmulpd %ymm8, %ymm4, %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm0

    incq %rdx
    jmp .L1_vec_k
.L1_vec_k_end:

    vmovupd %ymm0, (%rsi)
    addq $4, %rcx
    jmp .L1_vec_j

.L1_scalar_j_start:
    # scalar remainder for j = rcx .. nj-1
.L1_scalar_j:
    cmpq %rbx, %rcx
    jge .L1_next_i

    # &tmp[i][j]
    movq %rbp, %rdi
    imulq %rbx, %rdi
    addq %rcx, %rdi
    leaq (%r10,%rdi,8), %rsi

    vxorpd %xmm4, %xmm4, %xmm4   # scalar acc = 0
    xorq %rdx, %rdx
.L1_scalar_k:
    cmpq %r8, %rdx
    jge .L1_scalar_k_end

    movq %rbp, %rdi
    imulq %r8, %rdi
    addq %rdx, %rdi
    vmovsd (%r11,%rdi,8), %xmm5   # A[i][k]

    movq %rdx, %rdi
    imulq %rbx, %rdi
    addq %rcx, %rdi
    vmovsd (%r12,%rdi,8), %xmm6   # B[k][j]

    vmulsd %xmm14, %xmm5, %xmm7   # alpha * A[i][k]
    vfmadd231sd %xmm6, %xmm7, %xmm4

    incq %rdx
    jmp .L1_scalar_k
.L1_scalar_k_end:

    vmovsd %xmm4, (%rsi)
    incq %rcx
    jmp .L1_scalar_j

.L1_next_i:
    incq %rbp
    jmp .L1_outer_i
.L1_done_i:

    # ===================== PHASE 2: D = beta*D + tmp*C =====================
    xorq %rbp, %rbp           # i = 0
.L2_outer_i:
    cmpq %r15, %rbp
    jge .L2_done_i

    # vector j loop : j = 0 .. nl-4 step 4
    xorq %rcx, %rcx
    leaq -4(%r9), %rax        # nl-4
.L2_vec_j:
    cmpq %rax, %rcx
    jg  .L2_scalar_j_start

    # &D[i][j]
    movq %rbp, %rdi
    imulq %r9, %rdi
    addq %rcx, %rdi
    leaq (%r14,%rdi,8), %rsi

    # load D and multiply by beta
    vmovupd (%rsi), %ymm0
    vmulpd %ymm9, %ymm0, %ymm0

    # k loop over nj
    xorq %rdx, %rdx
.L2_vec_k:
    cmpq %rbx, %rdx
    jge .L2_vec_k_end

    # tmp[i][k]
    movq %rbp, %rdi
    imulq %rbx, %rdi
    addq %rdx, %rdi
    vmovsd (%r10,%rdi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # C[k][j..j+3]
    movq %rdx, %rdi
    imulq %r9, %rdi
    addq %rcx, %rdi
    vmovupd (%r13,%rdi,8), %ymm5

    vfmadd231pd %ymm5, %ymm4, %ymm0

    incq %rdx
    jmp .L2_vec_k
.L2_vec_k_end:

    vmovupd %ymm0, (%rsi)
    addq $4, %rcx
    jmp .L2_vec_j

.L2_scalar_j_start:
.L2_scalar_j:
    cmpq %r9, %rcx
    jge .L2_next_i

    # &D[i][j]
    movq %rbp, %rdi
    imulq %r9, %rdi
    addq %rcx, %rdi
    leaq (%r14,%rdi,8), %rsi

    # scalar D[i][j] = beta*D[i][j]
    vmovsd (%rsi), %xmm4
    vmulsd %xmm15, %xmm4, %xmm4

    xorq %rdx, %rdx
.L2_scalar_k:
    cmpq %rbx, %rdx
    jge .L2_scalar_k_end

    # tmp[i][k]
    movq %rbp, %rdi
    imulq %rbx, %rdi
    addq %rdx, %rdi
    vmovsd (%r10,%rdi,8), %xmm5

    # C[k][j]
    movq %rdx, %rdi
    imulq %r9, %rdi
    addq %rcx, %rdi
    vmovsd (%r13,%rdi,8), %xmm6

    vfmadd231sd %xmm6, %xmm5, %xmm4

    incq %rdx
    jmp .L2_scalar_k
.L2_scalar_k_end:

    vmovsd %xmm4, (%rsi)
    incq %rcx
    jmp .L2_scalar_j

.L2_next_i:
    incq %rbp
    jmp .L2_outer_i
.L2_done_i:

    # restore callee-saved registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
    .size mm2, .-mm2
