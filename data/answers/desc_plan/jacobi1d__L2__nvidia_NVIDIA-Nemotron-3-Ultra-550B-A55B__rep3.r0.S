.section .rodata
.align 32
inv3:
    .double 0.33333333333333331  # 1.0/3.0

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

    # Copy arguments to callee-saved registers
    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    movq    %rdi, %rbx        # tsteps counter
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # base pointer A
    movq    %rcx, %r13        # base pointer B

    # Compute interior = n - 2
    leaq    -2(%rbp), %rax
    # vec_count = interior / 4
    shrq    $2, %rax
    movq    %rax, %r14        # vector iteration count
    # rem = interior % 4
    movq    %rbp, %rax
    subq    $2, %rax
    andq    $3, %rax
    movq    %rax, %r15        # remainder count (0-3)

    # Load broadcast 1.0/3.0 into YMM3
    vbroadcastsd inv3(%rip), %ymm3

    # ============================================================
    # Outer loop over tsteps
    # ============================================================
outer_loop:
    testq   %rbx, %rbx
    jz      outer_done

    # ------------------------------------------------------------
    # Sub-step 1: B = stencil(A)
    # src base = A (%r12), dst base = B (%r13)
    # ------------------------------------------------------------
    movq    %r12, %r8         # src base
    movq    %r13, %r9         # dst base

    # Initialize running pointers:
    # RSI = src[i-1] = src base
    # RDI = src[i]   = src base + 8
    # RDX = src[i+1] = src base + 16
    # RCX = dst[i]   = dst base + 8
    movq    %r8, %rsi
    leaq    8(%r8), %rdi
    leaq    16(%r8), %rdx
    leaq    8(%r9), %rcx

    # Vector loop
    movq    %r14, %r10        # vector loop counter
    testq   %r10, %r10
    jz      1f                # skip vector loop if count == 0

vector_loop_1:
    vmovupd (%rsi), %ymm0     # load A[i-1 .. i+2]
    vmovupd (%rdi), %ymm1     # load A[i   .. i+3]
    vmovupd (%rdx), %ymm2     # load A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)     # store B[i .. i+3]
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %rdx
    addq    $32, %rcx
    decq    %r10
    jnz     vector_loop_1

1:  # Scalar remainder loop
    movq    %r15, %r11        # remainder counter
    testq   %r11, %r11
    jz      2f

scalar_loop_1:
    movsd   (%rsi), %xmm0
    addsd   (%rdi), %xmm0
    addsd   (%rdx), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r11
    jnz     scalar_loop_1

    # ------------------------------------------------------------
    # Sub-step 2: A = stencil(B)
    # src base = B (%r13), dst base = A (%r12)
    # ------------------------------------------------------------
2:
    movq    %r13, %r8         # src base = B
    movq    %r12, %r9         # dst base = A

    # Re-initialize running pointers
    movq    %r8, %rsi
    leaq    8(%r8), %rdi
    leaq    16(%r8), %rdx
    leaq    8(%r9), %rcx

    # Vector loop
    movq    %r14, %r10
    testq   %r10, %r10
    jz      3f

vector_loop_2:
    vmovupd (%rsi), %ymm0
    vmovupd (%rdi), %ymm1
    vmovupd (%rdx), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rsi
    addq    $32, %rdi
    addq    $32, %rdx
    addq    $32, %rcx
    decq    %r10
    jnz     vector_loop_2

3:  # Scalar remainder loop
    movq    %r15, %r11
    testq   %r11, %r11
    jz      4f

scalar_loop_2:
    movsd   (%rsi), %xmm0
    addsd   (%rdi), %xmm0
    addsd   (%rdx), %xmm0
    mulsd   %xmm3, %xmm0
    movsd   %xmm0, (%rcx)
    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rdx
    addq    $8, %rcx
    decq    %r11
    jnz     scalar_loop_2

4:
    # Next time step
    decq    %rbx
    jnz     outer_loop

outer_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
