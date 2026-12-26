.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) before pushing callee-saved registers
    movq    8(%rsp), %r10          # r

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx             # m
    movq    %rsi, %r12             # n
    movq    %rdx, %r13             # A
    movq    %rcx, %r14             # s
    movq    %r8,  %r15             # q
    movq    %r9,  %rbp             # p
    # r10 = r

    # Zero s (length m)
    xorq    %rax, %rax             # index = 0
    vxorpd  %ymm0, %ymm0, %ymm0    # zero vector
    cmpq    $4, %rbx
    jl      .Lzero_scalar
.Lzero_vector:
    vmovupd %ymm0, (%r14,%rax,8)   # store 4 zeros
    addq    $4, %rax
    cmpq    %rbx, %rax
    jne     .Lzero_vector
.Lzero_scalar:
    cmpq    %rbx, %rax
    jge     .Lzero_done
    movq    $0, (%r14,%rax,8)      # scalar zero
    incq    %rax
    jmp     .Lzero_scalar
.Lzero_done:

    # Main loop over rows i = 0..n-1
    xorq    %rcx, %rcx             # i = 0
.Lloop_i:
    # Load r[i] and broadcast to ymm1
    vmovsd  (%r10,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # Vector accumulator for q[i]
    vxorpd  %ymm0, %ymm0, %ymm0
    # Scalar accumulator for remainder
    vxorpd  %xmm6, %xmm6, %xmm6

    # Compute row pointer: A + i*m*8
    movq    %rcx, %r8
    imulq   %rbx, %r8
    leaq    (%r13,%r8,8), %r8      # %r8 = &A[i][0]

    # Vector loop count (m/4)
    movq    %rbx, %r9
    shrq    $2, %r9
    xorq    %rdx, %rdx             # j = 0

    testq   %r9, %r9
    jz      .Lloop_i_scalar

.Lloop_i_vector:
    # Load 4 elements of A[i][j..j+3] and p[j..j+3]
    vmovupd (%r8,%rdx,8), %ymm2    # A chunk
    vmovupd (%rbp,%rdx,8), %ymm3   # p chunk

    # q accumulator: ymm0 += ymm2 * ymm3
    vmulpd  %ymm2, %ymm3, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    # s update: s[j..j+3] += r_i * A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm4    # ymm4 = r_i * A chunk
    vmovupd (%r14,%rdx,8), %ymm5   # load s chunk
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r14,%rdx,8)   # store s chunk

    addq    $4, %rdx
    decq    %r9
    jnz     .Lloop_i_vector

.Lloop_i_scalar:
    cmpq    %rbx, %rdx
    jge     .Lloop_i_scalar_done

    # Scalar remainder (max 3 iterations)
    movsd   (%r8,%rdx,8), %xmm2    # A_ij
    movsd   %xmm2, %xmm3           # copy for s update
    mulsd   (%rbp,%rdx,8), %xmm2   # A_ij * p_j
    addsd   %xmm2, %xmm6           # scalar q accumulator

    mulsd   %xmm1, %xmm3           # A_ij * r_i
    movsd   (%r14,%rdx,8), %xmm4   # s_j
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r14,%rdx,8)   # store updated s_j

    incq    %rdx
    jmp     .Lloop_i_scalar

.Lloop_i_scalar_done:
    # Horizontal sum of vector accumulator (ymm0)
    vextractf128 $1, %ymm0, %xmm2  # high 128 bits
    vaddpd  %xmm2, %xmm0, %xmm0    # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0    # horizontal add within 128-bit
    # Add scalar remainder
    addsd   %xmm6, %xmm0
    # Store q[i]
    movsd   %xmm0, (%r15,%rcx,8)

    # Next row
    incq    %rcx
    cmpq    %r12, %rcx
    jne     .Lloop_i

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
