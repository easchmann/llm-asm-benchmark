    .text
    .globl mm2
    .type mm2, @function

mm2:
    # Prologue: save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp

    # Load arguments
    movq %rdi, %r15          # ni
    movq %rsi, %rbx          # nj
    movq %rdx, %r8           # nk
    movq %rcx, %r9           # nl
    # alpha in %xmm0, beta in %xmm1

    # Load stack-passed pointers (offset from rsp after pushes)
    # 8 pushes => 64 bytes + return address = 72, so:
    movq 72(%rsp), %r10      # tmp
    movq 80(%rsp), %r11      # A
    movq 88(%rsp), %r12      # B
    movq 96(%rsp), %r13      # C
    movq 104(%rsp), %r14     # D

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm8   # alpha
    vbroadcastsd %xmm1, %ymm9   # beta

    # Prepare offset multipliers
    movq %r15, %rbp           # save ni for later

    # ===================== PHASE 1: tmp = alpha * A * B =====================
    # for i in 0..ni-1
    xorq %r15, %r15           # i = 0
.L1_outer_i:
    cmpq %rbp, %r15
    jge .L1_done_i

    # j vector part: j = 0 .. nj-4 step 4
    xorq %rcx, %rcx           # j = 0
.L1_vec_j:
    leaq -4(%rbx), %rax       # nj-4
    cmpq %rax, %rcx
    jg  .L1_scalar_j          # if j > nj-4, go scalar

    # Load tmp[i][j..j+3] address
    movq %r15, %rdi           # i
    imulq %rbx, %rdi          # i*nj
    addq %rcx, %rdi           # + j
    leaq (%r10,%rdi,8), %rsi  # &tmp[i][j]

    # Zero accumulators: ymm0-ymm3
    vxorpd %ymm0, %ymm0, %ymm0
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %ymm3, %ymm3, %ymm3

    # k loop 0..nk-1
    xorq %rdx, %rdx           # k = 0
.L1_vec_k:
    cmpq %r8, %rdx
    jge .L1_vec_k_end

    # Load A[i][k]
    movq %r15, %rdi           # i
    imulq %r8, %rdi           # i*nk
    addq %rdx, %rdi           # + k
    vmovsd (%r11,%rdi,8), %xmm4   # A[i][k]

    # Broadcast A[i][k] to ymm4
    vbroadcastsd %xmm4, %ymm4

    # Load B[k][j..j+3] (address = B + (k*nj + j)*8)
    movq %rdx, %rdi           # k
    imulq %rbx, %rdi          # k*nj
    addq %rcx, %rdi           # + j
    vmovupd (%r12,%rdi,8), %ymm5   # B[k][j..j+3]

    # acc += alpha * A[i][k] * B[k][j..j+3]
    vmulpd %ymm8, %ymm4, %ymm6
    vfmadd231pd %ymm5, %ymm6, %ymm0

    # Repeats for other columns can be done by using different accumulators,
    # but here we only have one j-vector per k. To use 4 columns, we need 4 accumulators.
    # But we only have one B value per k, so we only need one accumulator for this j-vector.
    # If we plan to do multiple j-vectors, we would need more accumulators.
    # Since we only process one j-vector at a time, one accumulator is fine.
    # However, the plan says 4 accumulators, we can use them for unrolling over k.
    # We'll unroll k by 4: 

    # Let's do k unroll for better performance: access 4 k's at once.
    # But we can keep it simple: one accumulator per j-vector, k-loop.

    # Continue k loop
    incq %rdx
    jmp .L1_vec_k
.L1_vec_k_end:

    # Store accumulator to tmp[i][j..j+3]
    vmovupd %ymm0, (%rsi)

    # Next j += 4
    addq $4, %rcx
    jmp .L1_vec_j

.L1_scalar_j:
    # Handle remaining j values: j = rcx .. nj-1
.L1_scalar_loop:
    cmpq %rbx, %rcx
    jge .L1_next_i

    # scalar tmp[i][j] = sum over k
    movq %r15, %rdi
    imulq %rbx, %rdi
    addq %rcx, %rdi
    leaq (%r10,%rdi,8), %rsi   # &tmp[i][j]

    vxorpd %xmm4, %xmm4, %xmm4 # acc = 0
    xorq %rdx, %rdx            # k = 0
.L1_scalar_k:
    cmpq %r8, %rdx
    jge .L1_scalar_k_end

    movq %r15, %rdi            # i
    imulq %r8, %rdi            # i*nk
    addq %rdx, %rdi            # + k
    vmovsd (%r11,%rdi,8), %xmm5  # A[i][k]

    movq %rdx, %rdi            # k
    imulq %rbx, %rdi           # k*nj
    addq %rcx, %rdi            # + j
    vmovsd (%r12,%rdi,8), %xmm6  # B[k][j]

    vmulsd %xmm8, %xmm5, %xmm7   # alpha * A[i][k]
    vfmadd231sd %xmm6, %xmm7, %xmm4

    incq %rdx
    jmp .L1_scalar_k
.L1_scalar_k_end:

    vmovsd %xmm4, (%rsi)

    incq %rcx
    jmp .L1_scalar_loop

.L1_next_i:
    incq %r15
    jmp .L1_outer_i
.L1_done_i:

    # ===================== PHASE 2: D = beta*D + tmp*C =====================
    xorq %r15, %r15           # i = 0
.L2_outer_i:
    cmpq %rbp, %r15
    jge .L2_done_i

    # j vector part: j = 0 .. nl-4 step 4
    xorq %rcx, %rcx           # j = 0
.L2_vec_j:
    leaq -4(%r9), %rax        # nl-4
    cmpq %rax, %rcx
    jg  .L2_scalar_j

    # Load D[i][j..j+3] address
    movq %r15, %rdi
    imulq %r9, %rdi           # i*nl
    addq %rcx, %rdi
    leaq (%r14,%rdi,8), %rsi  # &D[i][j]

    # Load D and multiply by beta
    vmovupd (%rsi), %ymm0
    vmulpd %ymm9, %ymm0, %ymm0

    # k loop 0..nj-1
    xorq %rdx, %rdx           # k = 0
.L2_vec_k:
    cmpq %rbx, %rdx
    jge .L2_vec_k_end

    # Load tmp[i][k]
    movq %r15, %rdi
    imulq %rbx, %rdi
    addq %rdx, %rdi
    vmovsd (%r10,%rdi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Load C[k][j..j+3]
    movq %rdx, %rdi
    imulq %r9, %rdi           # k*nl
    addq %rcx, %rdi
    vmovupd (%r13,%rdi,8), %ymm5

    vfmadd231pd %ymm5, %ymm4, %ymm0

    incq %rdx
    jmp .L2_vec_k
.L2_vec_k_end:

    vmovupd %ymm0, (%rsi)

    addq $4, %rcx
    jmp .L2_vec_j

.L2_scalar_j:
    cmpq %r9, %rcx
    jge .L2_next_i

    # scalar D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
    movq %r15, %rdi
    imulq %r9, %rdi
    addq %rcx, %rdi
    leaq (%r14,%rdi,8), %rsi

    vmovsd (%rsi), %xmm4
    vmulsd %xmm9, %xmm4, %xmm4   # beta*D

    xorq %rdx, %rdx
.L2_scalar_k:
    cmpq %rbx, %rdx
    jge .L2_scalar_k_end

    movq %r15, %rdi
    imulq %rbx, %rdi
    addq %rdx, %rdi
    vmovsd (%r10,%rdi,8), %xmm5   # tmp[i][k]

    movq %rdx, %rdi
    imulq %r9, %rdi
    addq %rcx, %rdi
    vmovsd (%r13,%rdi,8), %xmm6   # C[k][j]

    vfmadd231sd %xmm6, %xmm5, %xmm4

    incq %rdx
    jmp .L2_scalar_k
.L2_scalar_k_end:

    vmovsd %xmm4, (%rsi)

    incq %rcx
    jmp .L2_scalar_j

.L2_next_i:
    incq %r15
    jmp .L2_outer_i
.L2_done_i:

    # Restore callee-saved registers
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    ret
    .size mm2, .-mm2
