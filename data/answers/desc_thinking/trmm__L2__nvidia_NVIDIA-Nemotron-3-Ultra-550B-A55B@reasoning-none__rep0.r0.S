.text
.global trmm
.type trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V AMD64 ABI:
#   rdi = m, rsi = n, rdx = alpha (passed in xmm0), rcx = A, r8 = B
# A is m x m unit lower triangular (row-major), B is m x n (row-major), B overwritten with alpha * A^T * B
trmm:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r12       # m
    movq    %rsi, %r13       # n
    movq    %rcx, %r14       # A
    movq    %r8,  %r15       # B
    # alpha is in xmm0

    # Broadcast alpha to ymm1
    vmovsd  %xmm0, %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Test for small n
    cmpq    $2, %r13
    jl      .L_scalar_n1
    je      .L_vector_n2

    # n >= 3: vectorized path
.L_vector_main:
    movq    %r12, %rax       # i = m-1
    decq    %rax
    jmp     .L_outer_loop_check

.L_outer_loop:
    # i in %rax
    # Compute rowA = A + i*m, rowBi = B + i*n
    imulq   %r12, %rax, %rbx
    leaq    (%r14, %rbx, 8), %rbx       # rowA
    imulq   %r13, %rax, %rcx
    leaq    (%r15, %rcx, 8), %rcx       # rowBi (destination)

    # Initialize accumulators to zero
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    # Inner loop over k = i+1 .. m-1
    leaq    1(%rax), %rdx       # k = i+1
    cmpq    %r12, %rdx
    jge     .L_inner_done

.L_inner_loop:
    # Load A[k,i]
    imulq   %r12, %rdx, %rsi
    addq    %rax, %rsi
    vmovsd  (%r14, %rsi, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Load B[k, j..j+3]
    imulq   %r13, %rdx, %rsi
    leaq    (%r15, %rsi, 8), %rsi

    vmovupd (%rsi), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm2

    # Check if we can load second vector
    leaq    32(%rsi), %r10
    movq    %r13, %r11
    subq    $4, %r11
    cmpq    $4, %r11
    jl      .L_inner_second_scalar
    vmovupd (%r10), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm3
    leaq    32(%r10), %r10
    subq    $4, %r11
    cmpq    $4, %r11
    jl      .L_inner_third_scalar
    vmovupd (%r10), %ymm5
    vfmadd231pd %ymm0, %ymm5, %ymm4
    jmp     .L_inner_loop_inc

.L_inner_third_scalar:
    # Handle remaining 1-3 elements for third vector
    movq    %r11, %r10
    testq   %r10, %r10
    jz      .L_inner_loop_inc
    vxorpd  %ymm5, %ymm5, %ymm5
    cmpq    $2, %r10
    jl      .L_inner_third_1
    vmovupd (%r10), %xmm5
    jmp     .L_inner_third_done
.L_inner_third_1:
    vmovsd  (%r10), %xmm5
.L_inner_third_done:
    vfmadd231pd %ymm0, %ymm5, %ymm4
    jmp     .L_inner_loop_inc

.L_inner_second_scalar:
    movq    %r11, %r10
    testq   %r10, %r10
    jz      .L_inner_loop_inc
    vxorpd  %ymm5, %ymm5, %ymm5
    cmpq    $2, %r10
    jl      .L_inner_second_1
    vmovupd (%r10), %xmm5
    jmp     .L_inner_second_done
.L_inner_second_1:
    vmovsd  (%r10), %xmm5
.L_inner_second_done:
    vfmadd231pd %ymm0, %ymm5, %ymm3
    jmp     .L_inner_loop_inc

.L_inner_loop_inc:
    incq    %rdx
    cmpq    %r12, %rdx
    jl      .L_inner_loop

.L_inner_done:
    # Add diagonal contribution (1.0 * B[i, :])
    vmovupd (%rcx), %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    # Check for second vector
    leaq    32(%rcx), %r10
    movq    %r13, %r11
    subq    $4, %r11
    cmpq    $4, %r11
    jl      .L_diag_second_scalar
    vmovupd (%r10), %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3
    leaq    32(%r10), %r10
    subq    $4, %r11
    cmpq    $4, %r11
    jl      .L_diag_third_scalar
    vmovupd (%r10), %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    jmp     .L_diag_done

.L_diag_third_scalar:
    movq    %r11, %r10
    testq   %r10, %r10
    jz      .L_diag_done
    vxorpd  %ymm0, %ymm0, %ymm0
    cmpq    $2, %r10
    jl      .L_diag_third_1
    vmovupd (%r10), %xmm0
    jmp     .L_diag_third_done
.L_diag_third_1:
    vmovsd  (%r10), %xmm0
.L_diag_third_done:
    vaddpd  %ymm0, %ymm4, %ymm4
    jmp     .L_diag_done

.L_diag_second_scalar:
    movq    %r11, %r10
    testq   %r10, %r10
    jz      .L_diag_done
    vxorpd  %ymm0, %ymm0, %ymm0
    cmpq    $2, %r10
    jl      .L_diag_second_1
    vmovupd (%r10), %xmm0
    jmp     .L_diag_second_done
.L_diag_second_1:
    vmovsd  (%r10), %xmm0
.L_diag_second_done:
    vaddpd  %ymm0, %ymm3, %ymm3

.L_diag_done:
    # Scale by alpha
    vmulpd  %ymm1, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vmulpd  %ymm1, %ymm4, %ymm4

    # Store results
    vmovupd %ymm2, (%rcx)
    leaq    32(%rcx), %r10
    movq    %r13, %r11
    subq    $4, %r11
    cmpq    $4, %r11
    jl      .L_store_second_scalar
    vmovupd %ymm3, (%r10)
    leaq    32(%r10), %r10
    subq    $4, %r11
    cmpq    $4, %r11
    jl      .L_store_third_scalar
    vmovupd %ymm4, (%r10)
    jmp     .L_outer_decrement

.L_store_third_scalar:
    movq    %r11, %r10
    testq   %r10, %r10
    jz      .L_outer_decrement
    cmpq    $2, %r10
    jl      .L_store_third_1
    vmovupd %xmm4, (%r10)
    jmp     .L_outer_decrement
.L_store_third_1:
    vmovsd  %xmm4, (%r10)
    jmp     .L_outer_decrement

.L_store_second_scalar:
    movq    %r11, %r10
    testq   %r10, %r10
    jz      .L_outer_decrement
    cmpq    $2, %r10
    jl      .L_store_second_1
    vmovupd %xmm3, (%r10)
    jmp     .L_outer_decrement
.L_store_second_1:
    vmovsd  %xmm3, (%r10)

.L_outer_decrement:
    testq   %rax, %rax
    jz      .L_epilogue
    decq    %rax

.L_outer_loop_check:
    testq   %rax, %rax
    jns     .L_outer_loop

    jmp     .L_epilogue

# n == 1: scalar path
.L_scalar_n1:
    movq    %r12, %rax
    decq    %rax
    jmp     .L_scalar_n1_outer_check

.L_scalar_n1_outer:
    imulq   %r12, %rax, %rbx
    addq    %rax, %rbx
    leaq    (%r14, %rbx, 8), %rbx       # A + i*m + i (diagonal)
    imulq   %r13, %rax, %rcx
    leaq    (%r15, %rcx, 8), %rcx       # B + i*1

    vmovsd  (%rcx), %xmm2               # acc = B[i,0]
    leaq    1(%rax), %rdx               # k = i+1

.L_scalar_n1_inner:
    cmpq    %r12, %rdx
    jge     .L_scalar_n1_inner_done
    imulq   %r12, %rdx, %rsi
    addq    %rax, %rsi
    vmovsd  (%r14, %rsi, 8), %xmm0      # A[k,i]
    imulq   %r13, %rdx, %rsi
    vmovsd  (%r15, %rsi, 8), %xmm1      # B[k,0]
    vfmadd231sd %xmm0, %xmm1, %xmm2
    incq    %rdx
    jmp     .L_scalar_n1_inner

.L_scalar_n1_inner_done:
    vmulsd  %xmm0, %xmm2, %xmm2         # scale by alpha (xmm0 still has alpha? No, xmm0 clobbered)
    # alpha is in xmm1 (ymm1), extract
    vmovsd  %xmm1, %xmm0
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx)

    testq   %rax, %rax
    jz      .L_epilogue
    decq    %rax

.L_scalar_n1_outer_check:
    testq   %rax, %rax
    jns     .L_scalar_n1_outer
    jmp     .L_epilogue

# n == 2: vectorized with 128-bit
.L_vector_n2:
    movq    %r12, %rax
    decq    %rax
    jmp     .L_vector_n2_outer_check

.L_vector_n2_outer:
    imulq   %r12, %rax, %rbx
    addq    %rax, %rbx
    leaq    (%r14, %rbx, 8), %rbx
    imulq   %r13, %rax, %rcx
    leaq    (%r15, %rcx, 8), %rcx

    vmovupd (%rcx), %xmm2               # load B[i,0..1]
    leaq    1(%rax), %rdx

.L_vector_n2_inner:
    cmpq    %r12, %rdx
    jge     .L_vector_n2_inner_done
    imulq   %r12, %rdx, %rsi
    addq    %rax, %rsi
    vmovsd  (%r14, %rsi, 8), %xmm0
    vbroadcastsd %xmm0, %xmm0
    imulq   %r13, %rdx, %rsi
    vmovupd (%r15, %rsi, 8), %xmm1
    vfmadd231pd %xmm0, %xmm1, %xmm2
    incq    %rdx
    jmp     .L_vector_n2_inner

.L_vector_n2_inner_done:
    vmulpd  %xmm1, %xmm2, %xmm2         # xmm1 has alpha broadcast? No, ymm1 has alpha. Use xmm1 from ymm1.
    vmovsd  %xmm1, %xmm0                # alpha in low 64 bits of xmm1
    vbroadcastsd %xmm0, %xmm0
    vmulpd  %xmm0, %xmm2, %xmm2
    vmovupd %xmm2, (%rcx)

    testq   %rax, %rax
    jz      .L_epilogue
    decq    %rax

.L_vector_n2_outer_check:
    testq   %rax, %rax
    jns     .L_vector_n2_outer

.L_epilogue:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size trmm, .-trmm
