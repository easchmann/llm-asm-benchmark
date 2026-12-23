.globl axpy
.text

axpy:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx

    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)

    # Save pointers in callee-saved registers (rbx, rcx)
    movq    %rsi, %rbx        # rbx = x pointer
    movq    %rdx, %rcx        # rcx = y pointer

    # Compute vector_count = n / 4 and remainder = n % 4
    movq    %rdi, %rax        # rax = n
    movq    %rax, %r8         # r8 = n (copy for remainder computation)
    shrq    $2, %rax          # rax = n / 4 (vector_count)
    andq    $3, %r8           # r8 = n % 4 (remainder)

    # Broadcast a into ymm0 for vector operations
    vbroadcastsd %xmm0, %ymm0

    # Check if vector_count > 0
    testq   %rax, %rax
    jz      .L_scalar_loop

    # Main vector loop: process 4 doubles per iteration
.L_vector_loop:
    vmovupd (%rbx), %ymm1     # load 4 doubles from x
    vmovupd (%rcx), %ymm2     # load 4 doubles from y
    vmulpd  %ymm0, %ymm1, %ymm1   # ymm1 = a * x
    vaddpd  %ymm1, %ymm2, %ymm2   # ymm2 = y + a*x
    vmovupd %ymm2, (%rcx)     # store back to y

    addq    $32, %rbx         # advance x pointer by 4 doubles
    addq    $32, %rcx         # advance y pointer by 4 doubles
    decq    %rax
    jnz     .L_vector_loop

    # Scalar tail loop (handles 0-3 remaining elements)
.L_scalar_loop:
    testq   %r8, %r8
    jz      .L_done

.L_scalar_tail:
    movsd   (%rbx), %xmm1     # load double from x
    movsd   (%rcx), %xmm2     # load double from y
    mulsd   %xmm0, %xmm1      # xmm1 = a * x
    addsd   %xmm1, %xmm2      # xmm2 = y + a*x
    movsd   %xmm2, (%rcx)     # store back to y

    addq    $8, %rbx          # advance x pointer by 1 double
    addq    $8, %rcx          # advance y pointer by 1 double
    decq    %r8
    jnz     .L_scalar_tail

.L_done:
    # Epilogue: restore callee-saved registers
    popq    %rbx
    popq    %rbp
    ret
