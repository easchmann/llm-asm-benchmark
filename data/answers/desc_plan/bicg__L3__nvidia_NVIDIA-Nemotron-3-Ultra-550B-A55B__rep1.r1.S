.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) before pushing callee-saved registers
    movq    8(%rsp), %r10          # r pointer

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register initialization
    movq    %rdi, %r13             # m
    movq    %rsi, %r12             # n
    movq    %rdx, %r14             # A
    movq    %rcx, %r15             # s
    movq    %r8,  %rbp             # q
    movq    %r9,  %rbx             # p
    # r10 already holds r

    movq    %rbp, %r8              # q_ptr = q
    movq    %r14, %r11             # A_row_ptr = A
    leaq    (,%r13,8), %rdi        # A_row_stride = m * 8

    # Initialize s to zero
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r9, %r9               # j = 0
    movq    %r13, %rax
    subq    $3, %rax               # m - 3
    js      .Lzero_scalar
.Lzero_vec:
    vmovupd %ymm0, (%r15,%r9,8)
    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Lzero_vec             # Fix: use jl (j < m-3) to avoid writing past m
.Lzero_scalar:
    cmpq    %r13, %r9
    jge     .Lzero_done
    vmovsd  %xmm0, (%r15,%r9,8)
    incq    %r9
    jmp     .Lzero_scalar
.Lzero_done:

    # Outer loop over rows i = 0 .. n-1
    testq   %r12, %r12
    jz      .Lend
.Louter:
    # Load r[i] and broadcast to 4 lanes
    vbroadcastsd (%r10), %ymm0

    # Zero vector accumulator for q[i]
    vxorpd  %ymm4, %ymm4, %ymm4

    # Inner loop over columns j = 0 .. m-1 step 4
    xorq    %r9, %r9               # j = 0
    movq    %r13, %rax
    subq    $3, %rax               # m - 3
    js      .Linner_scalar
.Linner_vec:
    # Load A[i, j:j+3]
    vmovupd (%r11,%r9,8), %ymm1
    # Load p[j:j+3]
    vmovupd (%rbx,%r9,8), %ymm2
    # Load s[j:j+3]
    vmovupd (%r15,%r9,8), %ymm3

    # s += A * r_i
    vmulpd  %ymm0, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r15,%r9,8)

    # Accumulate q[i] += A * p
    vmulpd  %ymm1, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    addq    $4, %r9
    cmpq    %rax, %r9
    jl      .Linner_vec            # Fix: use jl (j < m-3) to avoid reading/writing past m

.Linner_scalar:
    # Scalar remainder for last 1..3 elements
    vxorpd  %xmm5, %xmm5, %xmm5    # scalar q_rem
    cmpq    %r13, %r9
    jge     .Lhoriz_sum
.Lscalar_loop:
    vmovsd  (%r11,%r9,8), %xmm1    # A_ij
    vmovsd  (%rbx,%r9,8), %xmm2    # p_j
    vmovsd  (%r15,%r9,8), %xmm3    # s_j

    # s_j += A_ij * r_i
    vmulsd  %xmm0, %xmm1, %xmm6
    vaddsd  %xmm6, %xmm3, %xmm3
    vmovsd  %xmm3, (%r15,%r9,8)

    # q_rem += A_ij * p_j
    vmulsd  %xmm1, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    incq    %r9
    cmpq    %r13, %r9
    jl      .Lscalar_loop

.Lhoriz_sum:
    # Horizontal sum of ymm4 (4 doubles) + scalar remainder in xmm5
    vextractf128 $1, %ymm4, %xmm1
    vaddpd  %xmm1, %xmm4, %xmm4
    vmovhlps %xmm4, %xmm4, %xmm1
    vaddsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8)           # store q[i]

    # Advance pointers for next row
    addq    $8, %r10               # r++
    addq    %rdi, %r11             # A_row_ptr += m*8
    addq    $8, %r8                # q_ptr++

    decq    %r12
    jnz     .Louter

.Lend:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size bicg, .-bicg
