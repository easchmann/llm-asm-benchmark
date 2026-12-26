.section .rodata
.align 8
one_third:
    .double 0.33333333333333331   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers we will use (r12, r13)
    pushq   %r12
    pushq   %r13

    # Arguments (System V AMD64 ABI):
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdx, %r8          # r8 = A (base)
    movq    %rcx, %r9          # r9 = B (base)
    movq    %rsi, %r10         # r10 = n
    movq    %rdi, %r11         # r11 = tsteps (loop counter)

    # Compute n-2 and vector/remainder counts
    movq    %r10, %rax
    subq    $2, %rax           # rax = n-2
    movq    %rax, %r12         # r12 = n-2 (keep for each time step)
    shrq    $2, %rax           # rax = vector_count = (n-2)/4
    movq    %r12, %r13
    andq    $3, %r13           # r13 = remainder = (n-2)%4

    # Broadcast 1/3 to all lanes of ymm0
    vbroadcastsd  one_third(%rip), %ymm0

    # Main time-step loop
.tloop:
    # ---------------------------------------------------------
    # Update B from A: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # ---------------------------------------------------------
    # Vectorized part (4 doubles per iteration)
    movq    %r8, %rcx                  # v0_ptr = A
    leaq    8(%r8), %rdx               # v1_ptr = A+8
    leaq    16(%r8), %rsi              # v2_ptr = A+16
    leaq    8(%r9), %rdi               # B_ptr  = B+8
    movq    %r12, %rax
    shrq    $2, %rax                   # rax = vector_count
    testq   %rax, %rax
    jz      .b_scalar

.b_vec_loop:
    vmovupd (%rcx), %ymm1              # load A[i-1 .. i+2]
    vmovupd (%rdx), %ymm2              # load A[i   .. i+3]
    vmovupd (%rsi), %ymm3              # load A[i+1 .. i+4]
    vaddpd  %ymm2, %ymm1, %ymm1        # ymm1 = A[i-1]+A[i]
    vaddpd  %ymm3, %ymm1, %ymm1        # ymm1 = A[i-1]+A[i]+A[i+1]
    vmulpd  %ymm0, %ymm1, %ymm1        # ymm1 = (sum)/3
    vmovupd %ymm1, (%rdi)              # store to B[i..i+3]
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .b_vec_loop

.b_scalar:
    # Scalar remainder (0..3 elements)
    movq    %r13, %rax                 # remainder counter
    testq   %rax, %rax
    jz      .a_update

.b_scalar_loop:
    vmovsd  (%rcx), %xmm1              # A[i-1]
    vmovsd  (%rdx), %xmm2              # A[i]
    vmovsd  (%rsi), %xmm3              # A[i+1]
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1        # xmm0 holds 1/3 in low lane
    vmovsd  %xmm1, (%rdi)              # B[i]
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .b_scalar_loop

    # ---------------------------------------------------------
    # Update A from B: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # ---------------------------------------------------------
.a_update:
    movq    %r9, %rcx                  # v0_ptr = B
    leaq    8(%r9), %rdx               # v1_ptr = B+8
    leaq    16(%r9), %rsi              # v2_ptr = B+16
    leaq    8(%r8), %rdi               # A_ptr  = A+8
    movq    %r12, %rax
    shrq    $2, %rax                   # rax = vector_count
    testq   %rax, %rax
    jz      .a_scalar

.a_vec_loop:
    vmovupd (%rcx), %ymm1
    vmovupd (%rdx), %ymm2
    vmovupd (%rsi), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdi)
    addq    $32, %rcx
    addq    $32, %rdx
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .a_vec_loop

.a_scalar:
    movq    %r13, %rax
    testq   %rax, %rax
    jz      .tstep_done

.a_scalar_loop:
    vmovsd  (%rcx), %xmm1
    vmovsd  (%rdx), %xmm2
    vmovsd  (%rsi), %xmm3
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdi)
    addq    $8, %rcx
    addq    $8, %rdx
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .a_scalar_loop

.tstep_done:
    decq    %r11
    jnz     .tloop

    # Restore callee-saved registers and return
    popq    %r13
    popq    %r12
    ret

.size jacobi1d, .-jacobi1d
