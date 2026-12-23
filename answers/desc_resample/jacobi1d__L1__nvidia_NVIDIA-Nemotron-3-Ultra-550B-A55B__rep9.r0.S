.section .rodata
.align 8
one_third:
    .double 0.33333333333333331

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments: rdi = tsteps, rsi = n, rdx = A, rcx = B
    movq    %rdx, %r12          # A base
    movq    %rcx, %r13          # B base
    movq    %rsi, %r14          # n
    movq    %rdi, %r15          # tsteps

    # Load 1/3 into ymm3 (vector) and xmm3 (scalar)
    vmovsd  one_third(%rip), %xmm3
    vpbroadcastsd %xmm3, %ymm3

    # Compute vector_count = (n-2) / 4
    movq    %r14, %rax
    subq    $2, %rax
    shrq    $2, %rax
    movq    %rax, %rbx          # vector_count

    # Compute scalar_start = 1 + 4*vector_count
    leaq    1(%rax,%rax,4), %rbp  # 1 + 4*vector_count

    # Precompute n-2 for scalar loop bound
    movq    %r14, %r11
    subq    $2, %r11            # r11 = n-2

    # Vector base pointers (A+8, B+8) for i=1
    leaq    8(%r12), %r8        # A_vector_base
    leaq    8(%r13), %r9        # B_vector_base

.tstep_loop:
    testq   %r15, %r15
    jz      .done_tsteps

    # ---------- Update B from A ----------
    # Vectorized part
    movq    %rbx, %r10          # vector counter
    movq    %r8, %rsi           # A pointer (A[i])
    movq    %r9, %rdi           # B pointer (B[i])
    testq   %r10, %r10
    jz      .scalar_B_from_A

.vec_loop_B_from_A:
    vmovupd -8(%rsi), %ymm0     # A[i-1 .. i+2]
    vmovupd (%rsi), %ymm1       # A[i   .. i+3]
    vmovupd 8(%rsi), %ymm2      # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r10
    jnz     .vec_loop_B_from_A

.scalar_B_from_A:
    movq    %rbp, %rcx          # i = scalar_start
    cmpq    %r11, %rcx
    jg      .done_B_from_A

.scalar_loop_B_from_A:
    vmovsd  -8(%r12,%rcx,8), %xmm0   # A[i-1]
    vmovsd  (%r12,%rcx,8), %xmm1     # A[i]
    vmovsd  8(%r12,%rcx,8), %xmm2    # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rcx,8)
    incq    %rcx
    cmpq    %r11, %rcx
    jle     .scalar_loop_B_from_A

.done_B_from_A:

    # ---------- Update A from B ----------
    # Vectorized part
    movq    %rbx, %r10
    movq    %r9, %rsi           # B pointer (B[i])
    movq    %r8, %rdi           # A pointer (A[i])
    testq   %r10, %r10
    jz      .scalar_A_from_B

.vec_loop_A_from_B:
    vmovupd -8(%rsi), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd 8(%rsi), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %r10
    jnz     .vec_loop_A_from_B

.scalar_A_from_B:
    movq    %rbp, %rcx
    cmpq    %r11, %rcx
    jg      .done_A_from_B

.scalar_loop_A_from_B:
    vmovsd  -8(%r13,%rcx,8), %xmm0
    vmovsd  (%r13,%rcx,8), %xmm1
    vmovsd  8(%r13,%rcx,8), %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rcx,8)
    incq    %rcx
    cmpq    %r11, %rcx
    jle     .scalar_loop_A_from_B

.done_A_from_B:

    decq    %r15
    jnz     .tstep_loop

.done_tsteps:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
