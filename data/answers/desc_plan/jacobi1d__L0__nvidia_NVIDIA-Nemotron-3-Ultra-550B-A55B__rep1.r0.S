.section .rodata
.align 8
one_third:
    .double 0.33333333333333331483   # 1.0/3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # ---------- Prologue: save callee-saved registers ----------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ---------- Move arguments to callee-saved registers ----------
    movq    %rdi, %rbx        # tsteps (outer loop counter)
    movq    %rsi, %r12        # n
    movq    %rdx, %r13        # A base
    movq    %rcx, %r14        # B base

    # ---------- Pre-computation ----------
    # R11 = (n - 2) / 4   (vector iteration count)
    # R10 = (n - 2) % 4   (scalar remainder count)
    movq    %r12, %r11
    subq    $2, %r11                # R11 = n - 2
    movq    %r11, %r10
    andq    $3, %r10                # R10 = (n-2) % 4
    shrq    $2, %r11                # R11 = (n-2) / 4

    # Load constant 1.0/3.0 into XMM3 and broadcast to YMM3
    vmovsd  one_third(%rip), %xmm3
    vbroadcastsd %xmm3, %ymm3

    # ---------- Outer loop over tsteps ----------
outer_loop:
    # ==================== First stencil: B <- A ====================
    movq    %r13, %r15            # src_ptr = A
    leaq    8(%r14), %rbp         # dst_ptr = B + 8 (element 1)

    # ---- Vector loop (4 doubles per iteration) ----
    movq    %r11, %rcx            # RCX = vector iteration count
    testq   %rcx, %rcx
    je      first_scalar_loop
first_vector_loop:
    vmovupd (%r15), %ymm0                 # A[i-1 .. i+2]
    vmovupd 8(%r15), %ymm1                # A[i   .. i+3]
    vmovupd 16(%r15), %ymm2               # A[i+1 .. i+4]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0           # divide by 3.0

    vmovupd %ymm0, (%rbp)                 # store to B[i .. i+3]

    addq    $32, %r15                     # advance src by 4 doubles (32 bytes)
    addq    $32, %rbp                     # advance dst by 4 doubles
    decq    %rcx
    jne     first_vector_loop

    # ---- Scalar remainder loop ----
first_scalar_loop:
    movq    %r10, %rcx            # RCX = remainder count
    testq   %rcx, %rcx
    je      second_stencil
first_scalar_iter:
    vmovsd  (%r15), %xmm0                 # A[i-1]
    vmovsd  8(%r15), %xmm1                # A[i]
    vmovsd  16(%r15), %xmm2               # A[i+1]

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0           # divide by 3.0

    vmovsd  %xmm0, (%rbp)                 # store to B[i]

    addq    $8, %r15
    addq    $8, %rbp
    decq    %rcx
    jne     first_scalar_iter

    # ==================== Second stencil: A <- B ====================
second_stencil:
    movq    %r14, %r15            # src_ptr = B
    leaq    8(%r13), %rbp         # dst_ptr = A + 8 (element 1)

    # ---- Vector loop ----
    movq    %r11, %rcx
    testq   %rcx, %rcx
    je      second_scalar_loop
second_vector_loop:
    vmovupd (%r15), %ymm0
    vmovupd 8(%r15), %ymm1
    vmovupd 16(%r15), %ymm2

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0

    vmovupd %ymm0, (%rbp)

    addq    $32, %r15
    addq    $32, %rbp
    decq    %rcx
    jne     second_vector_loop

    # ---- Scalar remainder loop ----
second_scalar_loop:
    movq    %r10, %rcx
    testq   %rcx, %rcx
    je      outer_loop_next
second_scalar_iter:
    vmovsd  (%r15), %xmm0
    vmovsd  8(%r15), %xmm1
    vmovsd  16(%r15), %xmm2

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0

    vmovsd  %xmm0, (%rbp)

    addq    $8, %r15
    addq    $8, %rbp
    decq    %rcx
    jne     second_scalar_iter

    # ---------- Decrement outer loop counter and repeat ----------
outer_loop_next:
    decq    %rbx
    jne     outer_loop

    # ---------- Epilogue: restore callee-saved registers ----------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
