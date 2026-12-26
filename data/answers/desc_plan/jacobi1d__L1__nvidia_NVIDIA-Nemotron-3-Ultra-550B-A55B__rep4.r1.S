.section .rodata
.align 16
one_third:
    .double 0.33333333333333331483   # 1.0/3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Prologue: save callee-saved registers (6 registers = 48 bytes, keeps stack 16-byte aligned)
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument setup (System V AMD64):
    #   RDI = tsteps
    #   RSI = n
    #   RDX = A
    #   RCX = B
    # ------------------------------------------------------------
    movq    %rdi, %rbx          # RBX = tsteps (outer loop counter)
    movq    %rsi, %r12          # R12 = n
    subq    $2, %r12            # R12 = n_interior = n - 2
    movq    %rdx, %r13          # R13 = A
    movq    %rcx, %r14          # R14 = B

    # Compute num_vec = n_interior / 4, rem = n_interior % 4
    movq    %r12, %rax
    xorq    %rdx, %rdx
    movq    $4, %rcx
    divq    %rcx                # RAX = num_vec, RDX = rem
    movq    %rax, %rbp          # RBP = num_vec (callee-saved)
    movq    %rdx, %r15          # R15 = rem (callee-saved)

    # Load constant 1/3 into YMM4 (broadcast)
    vmovsd  one_third(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm4   # YMM4 = [1/3, 1/3, 1/3, 1/3]

    # ------------------------------------------------------------
    # Outer loop: repeat tsteps times
    # ------------------------------------------------------------
.outer_loop:
    testq   %rbx, %rbx
    jz      .done

    # ============================================================
    # First inner pass: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    # ============================================================
    # Vectorized loop (4 doubles per iteration)
    testq   %rbp, %rbp
    jz      .scalar_B_loop

    xorq    %rsi, %rsi          # RSI = vector loop counter (0 .. num_vec-1)
    movq    $1, %rdi            # RDI = i (starts at 1)
.vec_B_loop:
    # Load three overlapping vectors from A:
    #   v0 = A[i-1 .. i+2]   (address A + 8*(i-1))
    #   v1 = A[i   .. i+3]   (address A + 8*i)
    #   v2 = A[i+1 .. i+4]   (address A + 8*(i+1))
    vmovupd -8(%r13,%rdi,8), %ymm0        # v0
    vmovupd (%r13,%rdi,8), %ymm1          # v1
    vmovupd 8(%r13,%rdi,8), %ymm2         # v2

    # Sum: v0 + v1 + v2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0

    # Multiply by 1/3
    vmulpd  %ymm4, %ymm0, %ymm0

    # Store to B[i .. i+3]
    vmovupd %ymm0, (%r14,%rdi,8)

    # Increment i by 4, loop counter
    addq    $4, %rdi
    incq    %rsi
    cmpq    %rbp, %rsi
    jne     .vec_B_loop

    # ------------------------------------------------------------
    # Scalar remainder loop for B
    # ------------------------------------------------------------
.scalar_B_loop:
    testq   %r15, %r15
    jz      .first_pass_done

    movq    $1, %rcx            # RCX = remainder counter
    # RDI already holds the next i (1 + 4*num_vec)
.scalar_B_iter:
    # Load three doubles from A
    vmovsd  -8(%r13,%rdi,8), %xmm0      # A[i-1]
    vmovsd  (%r13,%rdi,8), %xmm1        # A[i]
    vmovsd  8(%r13,%rdi,8), %xmm2       # A[i+1]

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0         # XMM4 = low 64 bits of YMM4 (1/3)

    vmovsd  %xmm0, (%r14,%rdi,8)        # B[i]

    incq    %rdi
    incq    %rcx
    cmpq    %r15, %rcx
    jne     .scalar_B_iter

.first_pass_done:

    # ============================================================
    # Second inner pass: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    # ============================================================
    # Vectorized loop
    testq   %rbp, %rbp
    jz      .scalar_A_loop

    xorq    %rsi, %rsi
    movq    $1, %rdi
.vec_A_loop:
    vmovupd -8(%r14,%rdi,8), %ymm0
    vmovupd (%r14,%rdi,8), %ymm1
    vmovupd 8(%r14,%rdi,8), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0

    vmovupd %ymm0, (%r13,%rdi,8)

    addq    $4, %rdi
    incq    %rsi
    cmpq    %rbp, %rsi
    jne     .vec_A_loop

    # ------------------------------------------------------------
    # Scalar remainder loop for A
    # ------------------------------------------------------------
.scalar_A_loop:
    testq   %r15, %r15
    jz      .second_pass_done

    movq    $1, %rcx
.scalar_A_iter:
    vmovsd  -8(%r14,%rdi,8), %xmm0
    vmovsd  (%r14,%rdi,8), %xmm1
    vmovsd  8(%r14,%rdi,8), %xmm2

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0

    vmovsd  %xmm0, (%r13,%rdi,8)

    incq    %rdi
    incq    %rcx
    cmpq    %r15, %rcx
    jne     .scalar_A_iter

.second_pass_done:

    # Decrement outer loop counter and repeat
    decq    %rbx
    jnz     .outer_loop

.done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size jacobi1d, .-jacobi1d
