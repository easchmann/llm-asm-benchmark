.section .text
.globl mvt
.type mvt, @function
mvt:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments in callee-saved registers
    movq    %rdi, %r12          # n
    movq    %rsi, %r13          # x1
    movq    %rdx, %rbp          # x2
    movq    %rcx, %r14          # y_1
    movq    %r9,  %r15          # A
    # y_2 remains in %r8 (caller-saved, no calls inside)

    # ------------------------------------------------------------
    # Compute x1 += A * y_1
    # ------------------------------------------------------------
    xorq    %rbx, %rbx          # i = 0
.Loop_i:
    cmpq    %r12, %rbx
    jge     .Loop_i_end

    # Row base address: A + i * n * 8
    movq    %rbx, %rax
    imulq   %r12, %rax          # rax = i * n
    leaq    (%r15,%rax,8), %rsi # rsi = &A[i][0]

    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator = 0

    # Vectorized inner loop (4 doubles per iteration)
    movq    %r12, %rdx
    andq    $-4, %rdx           # vector limit (largest multiple of 4 <= n)
    xorq    %rax, %rax          # j = 0
.Loop_j_vec:
    cmpq    %rdx, %rax
    jge     .Loop_j_vec_end

    vmovupd (%rsi,%rax,8), %ymm1   # load 4 elements of A row
    vmovupd (%r14,%rax,8), %ymm2   # load 4 elements of y_1
    vfmadd231pd %ymm1, %ymm2, %ymm0 # acc += A_row * y_1
    addq    $4, %rax
    jmp     .Loop_j_vec

.Loop_j_vec_end:
    # Horizontal sum of ymm0 (4 doubles) -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    # xmm0[0] now holds sum of vector part

    # Scalar remainder loop
    movq    %r12, %rdx          # n
.Loop_j_scalar:
    cmpq    %rdx, %rax
    jge     .Loop_j_scalar_end

    vmovsd  (%rsi,%rax,8), %xmm1
    vmovsd  (%r14,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rax
    jmp     .Loop_j_scalar

.Loop_j_scalar_end:
    # Add accumulated sum to x1[i]
    vaddsd  (%r13,%rbx,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rbx,8)

    incq    %rbx
    jmp     .Loop_i

.Loop_i_end:

    # ------------------------------------------------------------
    # Compute x2 += A^T * y_2
    # ------------------------------------------------------------
    xorq    %rbx, %rbx          # j = 0
.Loop_j_outer:
    cmpq    %r12, %rbx
    jge     .Loop_j_outer_end

    # Broadcast y_2[j] to all lanes of ymm0
    vbroadcastsd (%r8,%rbx,8), %ymm0

    # Row base address for A^T column j (which is row j of A): A + j * n * 8
    movq    %rbx, %rax
    imulq   %r12, %rax          # rax = j * n
    leaq    (%r15,%rax,8), %rsi # rsi = &A[j][0]

    # Vectorized inner loop over i (4 doubles per iteration)
    movq    %r12, %rdx
    andq    $-4, %rdx           # vector limit
    xorq    %rax, %rax          # i = 0
.Loop_i_vec:
    cmpq    %rdx, %rax
    jge     .Loop_i_vec_end

    vmovupd (%rbp,%rax,8), %ymm1   # load x2[i..i+3]
    vmovupd (%rsi,%rax,8), %ymm2   # load A[j][i..i+3]
    vfmadd231pd %ymm0, %ymm2, %ymm1 # x2 += y_2[j] * A_row
    vmovupd %ymm1, (%rbp,%rax,8)   # store back
    addq    $4, %rax
    jmp     .Loop_i_vec

.Loop_i_vec_end:
    # Scalar remainder loop
    movq    %r12, %rdx
.Loop_i_scalar:
    cmpq    %rdx, %rax
    jge     .Loop_i_scalar_end

    vmovsd  (%rbp,%rax,8), %xmm1
    vmovsd  (%rsi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2    # y_2[j] * A[j][i]
    vaddsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp,%rax,8)
    addq    $1, %rax
    jmp     .Loop_i_scalar

.Loop_i_scalar_end:
    incq    %rbx
    jmp     .Loop_j_outer

.Loop_j_outer_end:

    # Clean up AVX state
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mvt, .-mvt
