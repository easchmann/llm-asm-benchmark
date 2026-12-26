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

    # If n-2 <= 0, nothing to do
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

    # ----- Outer loop over tsteps -----
.Ltstep_loop:
    # ---- A->B phase ----
    # Set rsi = A + i_stride (i=1), rdi = B + i_stride
    movq    %r13, %rsi
    addq    %r9, %rsi
    movq    %r14, %rdi
    addq    %r9, %rdi
    movq    %r12, %r8           # r8 = n-2 (i loop count)

.Li_loop_AtoB:
    # Add j_stride for j=1
    movq    %rsi, %rbp
    addq    %r10, %rbp
    movq    %rdi, %r11
    addq    %r10, %r11
    movq    %rbp, %rsi
    movq    %r11, %rdi
    movq    %r12, %rcx          # rcx = n-2 (j loop count)

.Lj_loop_AtoB:
    # Add 8 for k=1
    addq    $8, %rsi
    addq    $8, %rdi

    movq    %r12, %rdx          # rdx = n-2 (k loop count)

    # Vectorized inner loop with AVX2
    cmpq    $4, %rdx
    jl      .Lk_scalar_AtoB

    movq    %rdx, %r15
    shrq    $2, %r15            # r15 = k_count / 4

.Lk_vec_loop_AtoB:
    vmovupd (%rsi), %ymm1       # center
    vmovupd -8(%rsi), %ymm2     # back
    vmovupd 8(%rsi), %ymm3      # front
    vmovupd -0(%r10,%rsi), %ymm4   # left (one j step back)
    vmovupd 0(%r10,%rsi), %ymm5     # right (one j step forward)
    vmovupd -0(%r9,%rsi), %ymm6     # up (one i step back)
    vmovupd 0(%r9,%rsi), %ymm7      # down (one i step forward)

    vaddpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm6, %ymm7, %ymm6
    vaddpd  %ymm2, %ymm4, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm2   # ymm2 = sum of 6 neighbors

    vmulpd  .Lconst_0125(%rip), %ymm2, %ymm2
    vmulpd  .Lconst_6(%rip), %ymm1, %ymm3
    vsubpd  %ymm3, %ymm2, %ymm2   # 0.125*sum - 0.75*center
    vaddpd  %ymm1, %ymm2, %ymm2   # center + that

    vmovupd %ymm2, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r15
    jnz     .Lk_vec_loop_AtoB

    # Remainder (1-3 elements)
    movq    %rdx, %r15
    andq    $3, %r15
    testq   %r15, %r15
    jz      .Lk_done_AtoB

.Lk_rem_loop_AtoB:
    movsd   (%rsi), %xmm0       # center
    movsd   -8(%rsi), %xmm1     # back
    movsd   8(%rsi), %xmm2      # front
    movsd   -0(%r10,%rsi), %xmm3  # left
    movsd   0(%r10,%rsi), %xmm4   # right
    movsd   -0(%r9,%rsi), %xmm5   # up
    movsd   0(%r9,%rsi), %xmm6    # down

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6        # sum of 6 neighbors

    mulsd   .Lconst_0125(%rip), %xmm6
    mulsd   .Lconst_6(%rip), %xmm0
    subsd   %xmm0, %xmm6
    addsd   (%rsi), %xmm6       # add center (recompute since we clobbered xmm0)
    movsd   %xmm6, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r15
    jnz     .Lk_rem_loop_AtoB

.Lk_done_AtoB:
    # Move to next j
    addq    %r10, %rsi
    addq    %r10, %rdi
    decq    %rcx
    jnz     .Lj_loop_AtoB

    # Move to next i
    addq    %r9, %rsi
    addq    %r9, %rdi
    decq    %r8
    jnz     .Li_loop_AtoB

    jmp     .LBtoA_start

.Lk_scalar_AtoB:
    movq    %r12, %r15
.Lscalar_AtoB_loop:
    movsd   (%rsi), %xmm0       # center
    movsd   -8(%rsi), %xmm1     # back
    movsd   8(%rsi), %xmm2      # front
    movsd   -0(%r10,%rsi), %xmm3  # left
    movsd   0(%r10,%rsi), %xmm4   # right
    movsd   -0(%r9,%rsi), %xmm5   # up
    movsd   0(%r9,%rsi), %xmm6    # down

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6        # sum of 6 neighbors

    mulsd   .Lconst_0125(%rip), %xmm6
    movsd   (%rsi), %xmm7       # reload center
    mulsd   .Lconst_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   (%rsi), %xmm6
    movsd   %xmm6, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r15
    jnz     .Lscalar_AtoB_loop
    jmp     .Lk_done_AtoB

    # ---- B->A phase ----
.LBtoA_start:
    movq    %r14, %rsi           # B
    addq    %r9, %rsi
    movq    %r13, %rdi           # A
    addq    %r9, %rdi
    movq    %r12, %r8

.Li_loop_BtoA:
    movq    %rsi, %rbp
    addq    %r10, %rbp
    movq    %rdi, %r11
    addq    %r10, %r11
    movq    %rbp, %rsi
    movq    %r11, %rdi
    movq    %r12, %rcx

.Lj_loop_BtoA:
    addq    $8, %rsi
    addq    $8, %rdi

    movq    %r12, %rdx

    cmpq    $4, %rdx
    jl      .Lk_scalar_BtoA

    movq    %rdx, %r15
    shrq    $2, %r15

.Lk_vec_loop_BtoA:
    vmovupd (%rsi), %ymm1
    vmovupd -8(%rsi), %ymm2
    vmovupd 8(%rsi), %ymm3
    vmovupd -0(%r10,%rsi), %ymm4
    vmovupd 0(%r10,%rsi), %ymm5
    vmovupd -0(%r9,%rsi), %ymm6
    vmovupd 0(%r9,%rsi), %ymm7

    vaddpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm6, %ymm7, %ymm6
    vaddpd  %ymm2, %ymm4, %ymm2
    vaddpd  %ymm2, %ymm6, %ymm2

    vmulpd  .Lconst_0125(%rip), %ymm2, %ymm2
    vmulpd  .Lconst_6(%rip), %ymm1, %ymm3
    vsubpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2

    vmovupd %ymm2, (%rdi)

    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r15
    jnz     .Lk_vec_loop_BtoA

    movq    %rdx, %r15
    andq    $3, %r15
    testq   %r15, %r15
    jz      .Lk_done_BtoA

.Lk_rem_loop_BtoA:
    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    movsd   -0(%r10,%rsi), %xmm3
    movsd   0(%r10,%rsi), %xmm4
    movsd   -0(%r9,%rsi), %xmm5
    movsd   0(%r9,%rsi), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6

    mulsd   .Lconst_0125(%rip), %xmm6
    mulsd   .Lconst_6(%rip), %xmm0
    subsd   %xmm0, %xmm6
    addsd   (%rsi), %xmm6
    movsd   %xmm6, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r15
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

    jmp     .Ltstep_done

.Lk_scalar_BtoA:
    movq    %r12, %r15
.Lscalar_BtoA_loop:
    movsd   (%rsi), %xmm0
    movsd   -8(%rsi), %xmm1
    movsd   8(%rsi), %xmm2
    movsd   -0(%r10,%rsi), %xmm3
    movsd   0(%r10,%rsi), %xmm4
    movsd   -0(%r9,%rsi), %xmm5
    movsd   0(%r9,%rsi), %xmm6

    addsd   %xmm1, %xmm2
    addsd   %xmm3, %xmm4
    addsd   %xmm5, %xmm6
    addsd   %xmm2, %xmm4
    addsd   %xmm4, %xmm6

    mulsd   .Lconst_0125(%rip), %xmm6
    movsd   (%rsi), %xmm7
    mulsd   .Lconst_6(%rip), %xmm7
    subsd   %xmm7, %xmm6
    addsd   (%rsi), %xmm6
    movsd   %xmm6, (%rdi)

    addq    $8, %rsi
    addq    $8, %rdi
    decq    %r15
    jnz     .Lscalar_BtoA_loop
    jmp     .Lk_done_BtoA

.Ltstep_done:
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
.Lconst_6:
    .double 6.0
.Lend_heat3d:
    .size heat3d, .Lend_heat3d - heat3d
