.text
.global bicg
.type bicg, @function

bicg:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers and load 7th argument
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 5 pushes, the 7th argument (r) is at 48(%rsp)
    movq    48(%rsp), %r15        # r

    # Save arguments into callee-saved registers
    movq    %rdi, %rbx            # m
    movq    %rsi, %r12            # n
    movq    %rdx, %r13            # A
    movq    %rcx, %r14            # s
    # q is in %r8, p is in %r9 (keep them there)

    # Compute stride = m * 8 (bytes per row)
    movq    %rbx, %r10
    shlq    $3, %r10              # R10 = m * 8

    # ------------------------------------------------------------
    # Zero vector s (length m)
    # ------------------------------------------------------------
    movq    %rbx, %rcx            # RCX = m (element counter)
    movq    %r14, %rdi            # RDI = s pointer
    vxorpd  %ymm0, %ymm0, %ymm0   # YMM0 = 0

.Lzero_vec:
    cmpq    $4, %rcx
    jl      .Lzero_scalar
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lzero_vec

.Lzero_scalar:
    testq   %rcx, %rcx
    jz      .Lzero_done
    vmovq   %xmm0, (%rdi)         # store one double
    addq    $8, %rdi
    decq    %rcx
    jmp     .Lzero_scalar

.Lzero_done:

    # ------------------------------------------------------------
    # First computation: s = A^T * r
    # ------------------------------------------------------------
    movq    %r12, %r11            # R11 = n (rows remaining)
    movq    %r13, %rdi            # RDI = row_ptr (starts at A)
    movq    %r15, %rsi            # RSI = r_ptr

.Louter1:
    testq   %r11, %r11
    jz      .Lend_outer1

    # Broadcast r[i] to YMM0
    vbroadcastsd (%rsi), %ymm0

    movq    %rdi, %rax            # col_ptr_A = row_ptr
    movq    %r14, %rdx            # col_ptr_s = s base
    movq    %rbx, %rcx            # RCX = m

.Linner1_vec:
    cmpq    $4, %rcx
    jl      .Linner1_scalar
    vmovupd (%rax), %ymm1         # load A chunk
    vmovupd (%rdx), %ymm2         # load s chunk
    vmulpd  %ymm0, %ymm1, %ymm1   # A_chunk * r_i
    vaddpd  %ymm1, %ymm2, %ymm2   # s_chunk +=
    vmovupd %ymm2, (%rdx)         # store s chunk
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Linner1_vec

.Linner1_scalar:
    testq   %rcx, %rcx
    jz      .Linner1_done
    vmovsd  (%rax), %xmm1         # load A_val
    vmovsd  (%rdx), %xmm2         # load s_val
    vmulsd  %xmm0, %xmm1, %xmm1   # A_val * r_i (low 64 bits of YMM0)
    vaddsd  %xmm1, %xmm2, %xmm2   # s_val +=
    vmovsd  %xmm2, (%rdx)         # store
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jmp     .Linner1_scalar

.Linner1_done:
    addq    %r10, %rdi            # row_ptr += m*8
    addq    $8, %rsi              # r_ptr += 8
    decq    %r11
    jnz     .Louter1

.Lend_outer1:

    # ------------------------------------------------------------
    # Second computation: q = A * p
    # ------------------------------------------------------------
    movq    %r12, %r11            # R11 = n (rows remaining)
    movq    %r13, %rdi            # RDI = row_ptr (starts at A)
    movq    %r8,  %rsi            # RSI = q_ptr

.Louter2:
    testq   %r11, %r11
    jz      .Lend_outer2

    vxorpd  %ymm0, %ymm0, %ymm0   # YMM0 = 0 (vector accumulator)
    vxorpd  %xmm3, %xmm3, %xmm3   # XMM3 = 0 (scalar remainder)

    movq    %rdi, %rax            # col_ptr_A = row_ptr
    movq    %r9,  %rdx            # col_ptr_p = p base
    movq    %rbx, %rcx            # RCX = m

.Linner2_vec:
    cmpq    $4, %rcx
    jl      .Linner2_scalar
    vmovupd (%rax), %ymm1         # load A chunk
    vmovupd (%rdx), %ymm2         # load p chunk
    vmulpd  %ymm1, %ymm2, %ymm1   # A_chunk * p_chunk
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    addq    $32, %rax
    addq    $32, %rdx
    subq    $4, %rcx
    jmp     .Linner2_vec

.Linner2_scalar:
    testq   %rcx, %rcx
    jz      .Linner2_done
    vmovsd  (%rax), %xmm1         # A_val
    vmovsd  (%rdx), %xmm2         # p_val
    vmulsd  %xmm1, %xmm2, %xmm1   # A_val * p_val
    vaddsd  %xmm1, %xmm3, %xmm3   # scalar accumulator
    addq    $8, %rax
    addq    $8, %rdx
    decq    %rcx
    jmp     .Linner2_scalar

.Linner2_done:
    # Horizontal sum of YMM0 (4 partial sums) + XMM3
    vextractf128 $1, %ymm0, %xmm1   # XMM1 = high 128 bits (sum2, sum3)
    vaddpd   %xmm1, %xmm0, %xmm0    # XMM0 = [sum0+sum2, sum1+sum3]
    vhaddpd  %xmm0, %xmm0, %xmm0    # XMM0 = [total_vec, total_vec]
    vaddsd   %xmm3, %xmm0, %xmm0    # add scalar remainder
    vmovsd   %xmm0, (%rsi)          # store q[i]

    addq    %r10, %rdi            # row_ptr += m*8
    addq    $8, %rsi              # q_ptr += 8
    decq    %r11
    jnz     .Louter2

.Lend_outer2:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size bicg, .-bicg
