.section .rodata
.align 8
.LC_one_third:
    .double 0.33333333333333331483  # 1.0/3.0 in double precision

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument register assignment (System V AMD64 ABI)
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    movq    %rdi, %rbx        # RBX = tsteps (outer loop counter)
    movq    %rsi, %rbp        # RBP = n
    movq    %rdx, %r12        # R12 = base pointer A
    movq    %rcx, %r13        # R13 = base pointer B

    # Compute vec_end = 1 + 4 * floor((n-2)/4)
    movq    %rbp, %rax        # RAX = n
    subq    $2, %rax          # RAX = n-2 (interior count)
    cqto                      # Sign-extend RAX into RDX:RAX (n>=3 so positive)
    movq    $4, %rcx
    idivq   %rcx              # RAX = (n-2)/4 (vector iterations)
    leaq    1(, %rax, 4), %r15  # R15 = vec_end = 1 + 4*RAX

    # Load constant 1/3 into YMM4 (broadcast to all 4 lanes)
    vbroadcastsd .LC_one_third(%rip), %ymm4

    # Outer loop over tsteps
.Louter_loop:
    testq   %rbx, %rbx
    jz      .Lend_outer

    # ---------------------------------------------------------
    # Pass 1: Update B[1..n-2] from A
    # ---------------------------------------------------------
    # Vectorized loop: i = 1, 5, 9, ... while i < vec_end
    movq    $1, %r14            # R14 = i
.Lvec_loop_B:
    cmpq    %r15, %r14
    jge     .Lscalar_loop_B

    # Load three overlapping vectors from A
    vmovupd -8(%r12, %r14, 8), %ymm0    # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd (%r12, %r14, 8), %ymm1      # A[i], A[i+1], A[i+2], A[i+3]
    vmovupd 8(%r12, %r14, 8), %ymm2     # A[i+1], A[i+2], A[i+3], A[i+4]

    # Sum = (A[i-1] + A[i] + A[i+1]) / 3 for four consecutive i
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm5         # Multiply by 1/3
    vmovupd %ymm5, (%r13, %r14, 8)      # Store to B[i]

    addq    $4, %r14
    jmp     .Lvec_loop_B

# Scalar remainder loop for B
.Lscalar_loop_B:
    # Limit = n-1 (loop while i < n-1, i.e., i <= n-2)
    movq    %rbp, %rax
    decq    %rax                # RAX = n-1
.Lscalar_body_B:
    cmpq    %rax, %r14
    jge     .Lpass1_done

    vmovsd  -8(%r12, %r14, 8), %xmm0
    vaddsd  (%r12, %r14, 8), %xmm0, %xmm0
    vaddsd  8(%r12, %r14, 8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0      # XMM4 is low lane of YMM4
    vmovsd  %xmm0, (%r13, %r14, 8)

    incq    %r14
    jmp     .Lscalar_body_B

.Lpass1_done:

    # ---------------------------------------------------------
    # Pass 2: Update A[1..n-2] from B (swap source/destination)
    # ---------------------------------------------------------
    movq    $1, %r14            # R14 = i
.Lvec_loop_A:
    cmpq    %r15, %r14
    jge     .Lscalar_loop_A

    vmovupd -8(%r13, %r14, 8), %ymm0    # B[i-1]...
    vmovupd (%r13, %r14, 8), %ymm1
    vmovupd 8(%r13, %r14, 8), %ymm2

    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm4, %ymm3, %ymm5
    vmovupd %ymm5, (%r12, %r14, 8)      # Store to A[i]

    addq    $4, %r14
    jmp     .Lvec_loop_A

.Lscalar_loop_A:
    # RAX still holds n-1 from previous pass
.Lscalar_body_A:
    cmpq    %rax, %r14
    jge     .Lpass2_done

    vmovsd  -8(%r13, %r14, 8), %xmm0
    vaddsd  (%r13, %r14, 8), %xmm0, %xmm0
    vaddsd  8(%r13, %r14, 8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12, %r14, 8)

    incq    %r14
    jmp     .Lscalar_body_A

.Lpass2_done:

    # Decrement outer loop counter
    decq    %rbx
    jnz     .Louter_loop

.Lend_outer:
    # Clean up AVX/SSE transition state
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
