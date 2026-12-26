.section .rodata
.align 32
const_2:
    .double 2.0
const_0_125:
    .double 0.125

.section .text
.globl heat3d
.type heat3d, @function

heat3d:
    # ---------- Prologue: save callee-saved registers ----------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp                 # space for src_i_base, dst_i_base, i_counter, j_counter

    # ---------- Argument setup ----------
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %rbx                # rbx = tsteps (outer loop counter)
    movq    %rsi, %r12                # r12 = n
    movq    %rdx, %r14                # r14 = base address of A
    movq    %rcx, %r15                # r15 = base address of B

    # ---------- Precompute constants and strides ----------
    # Load 2.0 and 0.125 into vector and scalar registers
    vbroadcastsd  const_2(%rip), %ymm8
    vbroadcastsd  const_0_125(%rip), %ymm9
    movsd         const_2(%rip), %xmm8
    movsd         const_0_125(%rip), %xmm9

    # stride_j = n * 8 (bytes)
    leaq    (%r12,%r12,1), %rsi       # rsi = 2*n
    leaq    (%rsi,%rsi,1), %rsi       # rsi = 4*n
    leaq    (%rsi,%rsi,1), %rsi       # rsi = 8*n  (stride_j)

    # stride_i = n * n * 8 (bytes)
    movq    %r12, %rdi
    imulq   %r12, %rdi                # rdi = n*n
    shlq    $3, %rdi                  # rdi = n*n*8  (stride_i)

    # negative strides for up/front accesses
    movq    %rsi, %r10
    negq    %r10                      # r10 = -stride_j
    movq    %rdi, %r11
    negq    %r11                      # r11 = -stride_i

    # n_minus_1 = n - 1
    leaq    -1(%r12), %r13            # r13 = n-1

    # vector_loop_byte_count = ((n-2)/4) * 32
    leaq    -2(%r12), %rax            # rax = n-2
    sarq    $2, %rax                  # rax = (n-2)/4  (num_vectors)
    shlq    $5, %rax                  # rax = num_vectors * 32
    movq    %rax, %rbp                # rbp = vector_loop_byte_count

    # remainder elements per k-row (0..3)
    movq    %r12, %rax
    subq    $2, %rax
    andq    $3, %rax
    movq    %rax, %r9                 # r9 = remainder count (save in callee-saved? r9 is volatile, but we recompute per row. Keep in r9 for now, but r9 used in loops. Better recompute or use stack. We'll recompute in loop for simplicity.)

    # ---------- Time-step loop ----------
.time_step_loop:
    # Phase 0: src = A (r14), dst = B (r15)
    movq    %r14, %rdx                # rdx = src base
    movq    %r15, %rcx                # rcx = dst base
    # ---- Inner kernel (phase 0) ----
    # i loop: i_counter at 16(%rsp)
    movq    $1, %rax
    movq    %rax, 16(%rsp)            # i_counter = 1
.i_loop_0:
    movq    16(%rsp), %rax
    cmpq    %r13, %rax
    jge     .i_loop_done_0

    # src_i_base = rdx + i_counter * stride_i
    imulq   %rdi, %rax
    addq    %rdx, %rax
    movq    %rax, 0(%rsp)             # save src_i_base

    # dst_i_base = rcx + i_counter * stride_i
    movq    16(%rsp), %rax
    imulq   %rdi, %rax
    addq    %rcx, %rax
    movq    %rax, 8(%rsp)             # save dst_i_base

    # j loop: j_counter at 24(%rsp)
    movq    $1, %rax
    movq    %rax, 24(%rsp)            # j_counter = 1
.j_loop_0:
    movq    24(%rsp), %rax
    cmpq    %r13, %rax
    jge     .j_loop_done_0

    # src_ij_base = src_i_base + j_counter * stride_j
    movq    24(%rsp), %rax
    imulq   %rsi, %rax
    addq    0(%rsp), %rax
    movq    %rax, %r8                 # r8 = src_ij_base
    addq    $8, %r8                   # r8 = src_k_ptr (k=1)

    # dst_ij_base = dst_i_base + j_counter * stride_j
    movq    24(%rsp), %rax
    imulq   %rsi, %rax
    addq    8(%rsp), %rax
    movq    %rax, %rcx                # rcx = dst_ij_base (reuse rcx, dst base saved in r15)
    addq    $8, %rcx                  # rcx = dst_k_ptr

    # vector_end_ptr = src_k_ptr + rbp
    leaq    (%r8,%rbp), %rax          # rax = vector_end_ptr

    # ---- Vector loop (4 doubles per iteration) ----
.vector_loop_0:
    cmpq    %rax, %r8
    jge     .vector_loop_done_0

    # Load center, left, right, up, down, front, back
    vmovupd (%r8), %ymm0                      # center
    vmovupd -8(%r8), %ymm1                    # left (k-1)
    vmovupd 8(%r8), %ymm2                     # right (k+1)
    vmovupd (%r8,%r10), %ymm3                 # up (j-1)   [r8 - stride_j]
    vmovupd (%r8,%rsi), %ymm4                 # down (j+1) [r8 + stride_j]
    vmovupd (%r8,%r11), %ymm5                 # front (i-1)[r8 - stride_i]
    vmovupd (%r8,%rdi), %ymm6                 # back (i+1) [r8 + stride_i]

    # D_k = right - 2*center + left
    vmulpd  %ymm8, %ymm0, %ymm7               # 2*center
    vsubpd  %ymm7, %ymm2, %ymm7               # right - 2*center
    vaddpd  %ymm1, %ymm7, %ymm7               # + left = D_k

    # D_j = down - 2*center + up
    vmulpd  %ymm8, %ymm0, %ymm10              # 2*center
    vsubpd  %ymm10, %ymm4, %ymm10             # down - 2*center
    vaddpd  %ymm3, %ymm10, %ymm10             # + up = D_j

    # D_i = back - 2*center + front
    vmulpd  %ymm8, %ymm0, %ymm11              # 2*center
    vsubpd  %ymm11, %ymm6, %ymm11             # back - 2*center
    vaddpd  %ymm5, %ymm11, %ymm11             # + front = D_i

    # sum = D_i + D_j + D_k
    vaddpd  %ymm10, %ymm7, %ymm7              # D_k + D_j
    vaddpd  %ymm11, %ymm7, %ymm7              # + D_i

    # result = center + 0.125 * sum
    vmulpd  %ymm9, %ymm7, %ymm7               # 0.125 * sum
    vaddpd  %ymm0, %ymm7, %ymm7               # center + ...

    # Store result
    vmovupd %ymm7, (%rcx)

    # Advance pointers by 32 bytes (4 doubles)
    addq    $32, %r8
    addq    $32, %rcx
    jmp     .vector_loop_0

.vector_loop_done_0:
    # ---- Scalar remainder loop (0..3 elements) ----
    vzeroupper                          # clean transition to SSE
    movq    %r12, %rax
    subq    $2, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .scalar_done_0

.scalar_loop_0:
    # Load scalar doubles
    movsd   (%r8), %xmm0                      # center
    movsd   -8(%r8), %xmm1                    # left
    movsd   8(%r8), %xmm2                     # right
    movsd   (%r8,%r10), %xmm3                 # up
    movsd   (%r8,%rsi), %xmm4                 # down
    movsd   (%r8,%r11), %xmm5                 # front
    movsd   (%r8,%rdi), %xmm6                 # back

    # D_k = right - 2*center + left
    mulsd   %xmm8, %xmm0                      # 2*center (xmm0 = 2*center)
    subsd   %xmm0, %xmm2                      # right - 2*center
    addsd   %xmm1, %xmm2                      # + left = D_k (in xmm2)

    # D_j = down - 2*center + up
    movsd   (%r8), %xmm0                      # reload center
    mulsd   %xmm8, %xmm0                      # 2*center
    subsd   %xmm0, %xmm4                      # down - 2*center
    addsd   %xmm3, %xmm4                      # + up = D_j (in xmm4)

    # D_i = back - 2*center + front
    movsd   (%r8), %xmm0                      # reload center
    mulsd   %xmm8, %xmm0                      # 2*center
    subsd   %xmm0, %xmm6                      # back - 2*center
    addsd   %xmm5, %xmm6                      # + front = D_i (in xmm6)

    # sum = D_i + D_j + D_k
    addsd   %xmm4, %xmm2                      # D_k + D_j
    addsd   %xmm6, %xmm2                      # + D_i

    # result = center + 0.125 * sum
    mulsd   %xmm9, %xmm2                      # 0.125 * sum
    movsd   (%r8), %xmm0                      # center
    addsd   %xmm0, %xmm2                      # center + ...

    # Store result
    movsd   %xmm2, (%rcx)

    # Advance by 8 bytes (1 double)
    addq    $8, %r8
    addq    $8, %rcx
    decq    %rax
    jnz     .scalar_loop_0

.scalar_done_0:
    # increment j_counter
    movq    24(%rsp), %rax
    incq    %rax
    movq    %rax, 24(%rsp)
    jmp     .j_loop_0

.j_loop_done_0:
    # increment i_counter
    movq    16(%rsp), %rax
    incq    %rax
    movq    %rax, 16(%rsp)
    jmp     .i_loop_0

.i_loop_done_0:

    # Phase 1: swap src and dst (now src = B, dst = A)
    xchgq   %rdx, %rcx

    # ---- Inner kernel (phase 1) ----
    movq    $1, %rax
    movq    %rax, 16(%rsp)            # i_counter = 1
.i_loop_1:
    movq    16(%rsp), %rax
    cmpq    %r13, %rax
    jge     .i_loop_done_1

    imulq   %rdi, %rax
    addq    %rdx, %rax
    movq    %rax, 0(%rsp)

    movq    16(%rsp), %rax
    imulq   %rdi, %rax
    addq    %rcx, %rax
    movq    %rax, 8(%rsp)

    movq    $1, %rax
    movq    %rax, 24(%rsp)            # j_counter = 1
.j_loop_1:
    movq    24(%rsp), %rax
    cmpq    %r13, %rax
    jge     .j_loop_done_1

    movq    24(%rsp), %rax
    imulq   %rsi, %rax
    addq    0(%rsp), %rax
    movq    %rax, %r8
    addq    $8, %r8

    movq    24(%rsp), %rax
    imulq   %rsi, %rax
    addq    8(%rsp), %rax
    movq    %rax, %rcx
    addq    $8, %rcx

    leaq    (%r8,%rbp), %rax

.vector_loop_1:
    cmpq    %rax, %r8
    jge     .vector_loop_done_1

    vmovupd (%r8), %ymm0
    vmovupd -8(%r8), %ymm1
    vmovupd 8(%r8), %ymm2
    vmovupd (%r8,%r10), %ymm3
    vmovupd (%r8,%rsi), %ymm4
    vmovupd (%r8,%r11), %ymm5
    vmovupd (%r8,%rdi), %ymm6

    vmulpd  %ymm8, %ymm0, %ymm7
    vsubpd  %ymm7, %ymm2, %ymm7
    vaddpd  %ymm1, %ymm7, %ymm7

    vmulpd  %ymm8, %ymm0, %ymm10
    vsubpd  %ymm10, %ymm4, %ymm10
    vaddpd  %ymm3, %ymm10, %ymm10

    vmulpd  %ymm8, %ymm0, %ymm11
    vsubpd  %ymm11, %ymm6, %ymm11
    vaddpd  %ymm5, %ymm11, %ymm11

    vaddpd  %ymm10, %ymm7, %ymm7
    vaddpd  %ymm11, %ymm7, %ymm7

    vmulpd  %ymm9, %ymm7, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm7

    vmovupd %ymm7, (%rcx)

    addq    $32, %r8
    addq    $32, %rcx
    jmp     .vector_loop_1

.vector_loop_done_1:
    vzeroupper
    movq    %r12, %rax
    subq    $2, %rax
    andq    $3, %rax
    testq   %rax, %rax
    jz      .scalar_done_1

.scalar_loop_1:
    movsd   (%r8), %xmm0
    movsd   -8(%r8), %xmm1
    movsd   8(%r8), %xmm2
    movsd   (%r8,%r10), %xmm3
    movsd   (%r8,%rsi), %xmm4
    movsd   (%r8,%r11), %xmm5
    movsd   (%r8,%rdi), %xmm6

    mulsd   %xmm8, %xmm0
    subsd   %xmm0, %xmm2
    addsd   %xmm1, %xmm2

    movsd   (%r8), %xmm0
    mulsd   %xmm8, %xmm0
    subsd   %xmm0, %xmm4
    addsd   %xmm3, %xmm4

    movsd   (%r8), %xmm0
    mulsd   %xmm8, %xmm0
    subsd   %xmm0, %xmm6
    addsd   %xmm5, %xmm6

    addsd   %xmm4, %xmm2
    addsd   %xmm6, %xmm2

    mulsd   %xmm9, %xmm2
    movsd   (%r8), %xmm0
    addsd   %xmm0, %xmm2

    movsd   %xmm2, (%rcx)

    addq    $8, %r8
    addq    $8, %rcx
    decq    %rax
    jnz     .scalar_loop_1

.scalar_done_1:
    movq    24(%rsp), %rax
    incq    %rax
    movq    %rax, 24(%rsp)
    jmp     .j_loop_1

.j_loop_done_1:
    movq    16(%rsp), %rax
    incq    %rax
    movq    %rax, 16(%rsp)
    jmp     .i_loop_1

.i_loop_done_1:

    # Decrement time-step counter and loop
    decq    %rbx
    jnz     .time_step_loop

    # ---------- Epilogue ----------
    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size heat3d, .-heat3d
