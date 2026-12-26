    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdi, %rax          # rax = tsteps (loop counter)
    movq    %rsi, %rbx          # rbx = n
    movq    %rdx, %r13          # r13 = A
    movq    %rcx, %r14          # r14 = B

    # Compute n-2 = number of interior points per dimension
    leaq    -2(%rbx), %r12      # r12 = n-2

    # If n-2 <= 0, nothing to do (shouldn't happen per spec, but safe)
    testq   %r12, %r12
    jle     .Ldone

    # Compute strides (in bytes)
    # j_stride = n * 8
    movq    %rbx, %r10
    shlq    $3, %r10            # r10 = n*8
    # i_stride = n * n * 8
    movq    %rbx, %r9
    imulq   %rbx, %r9
    shlq    $3, %r9             # r9 = n*n*8

    # Load 0.125 into xmm0 (and ymm0 for AVX)
    movq    $0x3FB0000000000000, %xmm0   # 0.125 as double
    # Broadcast to ymm if we use AVX – we'll use vbroadcastsd later
    # Actually use a memory constant approach
    # (We'll use scalar for simplicity; vectorized code below uses ymm)

    # ----- Outer loop over tsteps -----
.Ltstep_loop:
    movq    %r13, %rdx          # rdx = current A pointer
    movq    %r14, %rcx          # rcx = current B pointer

    # ---- A->B phase ----
    # for i = 1 .. n-2
    movq    $1, %r15            # i index
    movq    %r9, %r11           # use r11 as stride offset for i
    # We'll compute base for each i
    leaq    (%rdx,%r9,1), %rsi  # rsi = A + i_stride (i=1)
    leaq    (%rcx,%r9,1), %rdi  # rdi = B + i_stride
    # rsi/rdi now point to A[1][0][0] and B[1][0][0]
    # We'll increment by i_stride each iteration

    movq    %r12, %r8           # r8 = n-2 (i loop count)

.Li_loop_AtoB:
    # for j = 1 .. n-2
    # rsi points to A[i][0][0], rdi to B[i][0][0]
    # We'll add j_stride*(j-1) to get A[i][j][0], but easier: start at j=1
    # Since j starts at 1, we add j_stride
    leaq    (%rsi,%r10,1), %rsi # rsi = A[i][1][0]
    leaq    (%rdi,%r10,1), %rdi # rdi = B[i][1][0]

    movq    %r12, %rcx          # rcx = n-2 (j loop count)

.Lj_loop_AtoB:
    # for k = 1 .. n-2
    # rsi points to A[i][j][0], rdi to B[i][j][0]
    # we need k starting at 1, so add 8
    leaq    8(%rsi), %rsi       # rsi = A[i][j][1]
    leaq    8(%rdi), %rdi       # rdi = B[i][j][1]

    movq    %r12, %rdx          # rdx = n-2 (k loop count)

    # Vectorized inner loop with AVX2
    # Check if we can do 4 at a time
    cmpq    $4, %rdx
    jl      .Lk_scalar_AtoB

    # Vector loop: process 4 elements at a time
    movq    %rdx, %r11
    shrq    $2, %r11            # r11 = k_count / 4

    # Precompute neighbor offsets
    # We'll use r8 for temp

.Lk_vec_loop_AtoB:
    # Load center, up, down, left, right, front, back for 4 k's
    # center = A[i][j][k], k = current pointer
    vmovupd (%rsi), %ymm1       # ymm1 = A[i][j][k..k+3]
    vmovupd -8(%rsi), %ymm2     # ymm2 = A[i][j][k-1..k+2] (back)
    vmovupd 8(%rsi), %ymm3      # ymm3 = A[i][j][k+1..k+4] (front)
    vmovupd -32(%rsi,%r10), %ymm4  # ymm4 = A[i][j-1][k..k+3] (left)
    vmovupd 32(%rsi,%r10), %ymm5   # ymm5 = A[i][j+1][k..k+3] (right)
    vmovupd -32(%rsi,%r9), %ymm6   # ymm6 = A[i-1][j][k..k+3] (up)
    vmovupd 32(%rsi,%r9), %ymm7    # ymm7 = A[i+1][j][k..k+3] (down)

    # Compute sum of neighbors
    vaddpd  %ymm2, %ymm3, %ymm2 # ymm2 = back+front
    vaddpd  %ymm4, %ymm5, %ymm4 # ymm4 = left+right
    vaddpd  %ymm6, %ymm7, %ymm6 # ymm6 = up+down
    vaddpd  %ymm2, %ymm4, %ymm2 # ymm2 = back+front+left+right
    vaddpd  %ymm2, %ymm6, %ymm2 # ymm2 = sum of all 6 neighbors

    # Compute center*6 and subtract
    vmulpd  $6, %ymm1, %ymm3    # ymm3 = 6*center
    vsubpd  %ymm3, %ymm2, %ymm2 # ymm2 = sum_neighbors - 6*center
    vmulpd  .Lconst_0125(%rip), %ymm2, %ymm2 # ymm2 = 0.125*(sum-6c)
    vaddpd  %ymm1, %ymm2, %ymm2 # ymm2 = center + that

    # Store to B
    vmovupd %ymm2, (%rdi)

    # Advance pointers by 4 doubles (32 bytes)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r11
    jnz     .Lk_vec_loop_AtoB

    # Handle remainder (rdx % 4)
    movq    %rdx, %r11
    andq    $3, %r11            # remainder
    testq   %r11, %r11
    jz      .Lk_done_AtoB

    # Scalar remainder loop
.Lk_rem_loop_AtoB:
    movsd   (%rsi), %xmm0       # center
    movsd   -8(%rsi), %xmm1     # back
    movsd   8(%rsi), %xmm2      # front
    movsd   -32(%rsi,%r10), %xmm3  # left
    movsd   32(%rsi,%r10), %xmm4   # right
    movsd   -32(%rsi,%r9), %xmm5   # up
    movsd   32(%rsi,%r9), %xmm6    # down

    addsd   %xmm1, %xmm2        # back+front
    addsd   %xmm3, %xmm4        # left+right
    addsd   %xmm5, %xmm6        # up+down
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6        # sum_neighbors
    mulsd   %xmm0, %xmm1        # center (for later use)
    movsd   .Lconst_0125(%rip), %xmm7
    mulsd   %xmm7, %xmm6        # 0.125*sum
    movsd   %xmm0, %xmm1
    mulsd   $6, %xmm1, %xmm1    # 6*center
    subsd   %xmm1, %xmm6        # sum-6c
    mulsd   %xmm7, %xmm6        # 0.125*(sum-6c)
    addsd   %xmm0, %xmm6        # center + that
    movsd   %xmm6, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r11
    jnz     .Lk_rem_loop_AtoB

.Lk_done_AtoB:
    # Move to next j: advance by j_stride
    addq    %r10, %rsi
    addq    %r10, %rdi
    decq    %rcx
    jnz     .Lj_loop_AtoB

    # Move to next i: advance by i_stride
    addq    %r9, %rsi
    addq    %r9, %rdi
    decq    %r8
    jnz     .Li_loop_AtoB

.Lk_scalar_AtoB:
    # Scalar fallback (n-2 < 4)
    movq    %r12, %r11
.Lscalar_AtoB_loop:
    movsd   (%rsi), %xmm0       # center
    movsd   -8(%rsi), %xmm1     # back
    movsd   8(%rsi), %xmm2      # front
    movsd   -32(%rsi,%r10), %xmm3  # left
    movsd   32(%rsi,%r10), %xmm4   # right
    movsd   -32(%rsi,%r9), %xmm5   # up
    movsd   32(%rsi,%r9), %xmm6    # down

    addsd   %xmm1, %xmm2        # back+front
    addsd   %xmm3, %xmm4        # left+right
    addsd   %xmm5, %xmm6        # up+down
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6        # sum_neighbors
    movsd   .Lconst_0125(%rip), %xmm7
    mulsd   %xmm7, %xmm6        # 0.125*sum
    movsd   %xmm0, %xmm1
    mulsd   $6, %xmm1, %xmm1    # 6*center
    subsd   %xmm1, %xmm6        # sum-6c
    mulsd   %xmm7, %xmm6        # 0.125*(sum-6c)
    addsd   %xmm0, %xmm6        # center + that
    movsd   %xmm6, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r11
    jnz     .Lscalar_AtoB_loop
    jmp     .Lk_done_AtoB

    # ---- B->A phase ----
.LBtoA_start:
    movq    %r14, %rdx          # rdx = B
    movq    %r13, %rcx          # rcx = A
    movq    %r12, %r8
    movq    %rdx, %rsi
    movq    %rcx, %rdi
    addq    %r9, %rsi
    addq    %r9, %rdi

.Li_loop_BtoA:
    leaq    (%rsi,%r10,1), %rsi
    leaq    (%rdi,%r10,1), %rdi
    movq    %r12, %rcx

.Lj_loop_BtoA:
    leaq    8(%rsi), %rsi
    leaq    8(%rdi), %rdi
    movq    %r12, %rdx

    cmpq    $4, %rdx
    jl      .Lk_scalar_BtoA

    movq    %rdx, %r11
    shrq    $2, %r11

.Lk_vec_loop_BtoA:
    vmovupd (%rsi), %ymm1
    vmovupd -8(%rsi), %ymm2
    vmovupd 8(%rsi), %ymm3
    vmovupd -32(%rsi,%r10), %ymm4
    vmovupd 32(%rsi,%r10), %ymm5
    vmovupd -32(%rsi,%r9), %ymm6
    vmovupd 32(%rsi,%r9), %ymm7

    vaddpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm6, %ymm7, %ymm6
    vaddpd  %ymm2, %ymm4, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm2

    vmulpd  $6, %ymm1, %ymm3
    vsubpd  %ymm3, %ymm2, %ymm2
    vmulpd  .Lconst_0125(%rip), %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2

    vmovupd %ymm2, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r11
    jnz     .Lk_vec_loop_BtoA

    movq    %rdx, %r11
    andq    $3, %r11
    testq   %r11, %r11
    jz      .Lk_done_BtoA

.Lk_rem_loop_BtoA:
    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    movsd   -32(%rsi,%r10), %xmm3
    movsd   32(%rsi,%r10), %xmm4
    movsd   -32(%rsi,%r9), %xmm5
    movsd   32(%rsi,%r9), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6
    movsd   .Lconst_0125(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm0, %xmm1
    mulsd   $6, %xmm1, %xmm1
    subsd   %xmm1, %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm0, %xmm6
    movsd   %xmm6, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r11
    jnz     .Lk_rem_loop_BtoA

.Lk_done_BtoA:
    addq    %r10, %rsi
    addq    %r10, %rdi
    decq    %rcx
    jnz     .Lj_loop_BtoA

    addq    %r9, %rsi
    addq    %r9, %rdi
    decq    %r8
    jnz     .Li_loop_BtoA

.Lk_scalar_BtoA:
    movq    %r12, %r11
.Lscalar_BtoA_loop:
    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    movsd   -32(%rsi,%r10), %xmm3
    movsd   32(%rsi,%r10), %xmm4
    movsd   -32(%rsi,%r9), %xmm5
    movsd   32(%rsi,%r9), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6
    movsd   .Lconst_0125(%rip), %xmm7
    mulsd   %xmm7, %xmm6
    movsd   %xmm0, %xmm1
    mulsd   $6, %xmm1, %xmm1
    subsd   %xmm1, %xmm6
    mulsd   %xmm7, %xmm6
    addsd   %xmm0, %xmm6
    movsd   %xmm6, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r11
    jnz     .Lscalar_BtoA_loop
    jmp     .Lk_done_BtoA

    # Decrement tsteps counter
    decq    %rax
    jnz     .Ltstep_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lconst_0125:
    .double 0.125
    .size heat3d, .-heat3d
