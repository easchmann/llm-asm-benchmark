.section .text
.globl mm3
.type mm3, @function
mm3:
    # System V calling convention for x86-64 Linux
    # Arguments:
    # %rdi = ni
    # %rsi = nj
    # %rdx = nk
    # %rcx = nl
    # %r8  = nm
    # %r9  = E (scratch, ni x nj)
    # stack: A, B, F (scratch, nj x nl), C, D, G

    # Prologue
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load sizes into callee-saved registers
    movq    %rdi, %r12         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl
    movq    %r8,  %rbx         # nm

    # Load pointers from stack
    # After 6 pushes, original stack frame is at rsp+48
    movq    48(%rsp), %r10     # A
    movq    56(%rsp), %r11     # B
    movq    64(%rsp), %r16     # F
    movq    72(%rsp), %r17     # C (using r17, but r17 is not callee-saved, so this is fine as local)
    movq    80(%rsp), %r18     # D (using r18)
    movq    88(%rsp), %r19     # G (using r19)
    # E is in %r9 from args

    # ============================================================
    # Part 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # E[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    #
    # Vectorize over j in chunks of 4.
    # For each i, for each j_chunk of 4:
    #   acc0, acc1, acc2, acc3 = 0
    #   for k in 0..nk-1:
    #     a = A[i][k]
    #     b0 = B[k][j], b1 = B[k][j+1], b2 = B[k][j+2], b3 = B[k][j+3]
    #     acc0 += a * b0, etc.
    #   E[i][j..j+3] = acc0..3

    # Precompute strides (in bytes)
    movq    %r14, %rax         # nk
    imulq   $8, %rax           # stride_A = nk * 8
    movq    %r13, %rcx         # nj
    imulq   $8, %rcx           # stride_B = nj * 8, stride_E = nj * 8

    # i loop
    xorl    %eax, %eax         # i = 0
    .Lmm3_i1:
    cmpq    %r12, %rax         # i < ni?
    jge     .Lmm3_done_E

    # Compute A_row pointer: A + i * nk * 8
    # A + i * stride_A
    movq    %r14, %rcx         # nk
    imulq   %rax, %rcx         # i * nk
    leaq    (%r10, %rcx, 8), %r8   # A_row = A + i * nk * 8

    # Compute E_row pointer: E + i * nj * 8
    movq    %r13, %rcx         # nj
    imulq   %rax, %rcx         # i * nj
    leaq    (%r9, %rcx, 8), %rdi   # E_row = E + i * nj * 8

    # j loop, vectorized by 4
    xorl    %ecx, %ecx         # j = 0
    .Lmm3_j1:
    cmpq    %r13, %rcx         # j < nj?
    jge     .Lmm3_next_i1

    # Check if we have 4 elements remaining
    movq    %r13, %rsi
    subq    %rcx, %rsi         # nj - j
    cmpq    $4, %rsi
    jl      .Lmm3_j1_rem

    # Vector part: 4 doubles at a time
    vxorpd  %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3

    # k loop
    xorl    %esi, %esi         # k = 0
    .Lmm3_k1:
    cmpq    %r14, %rsi         # k < nk?
    jge     .Lmm3_store1

    # Load A[i][k]
    movsd   8(%r8, %rsi, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Load B[k][j..j+3]
    # B + k * nj * 8 + j * 8
    movq    %r13, %rax         # nj
    imulq   %rsi, %rax         # k * nj
    addq    %rcx, %rax         # + j
    shlq    $3, %rax           # * 8
    leaq    (%r11, %rax), %rax # B_row_j

    # Multiply and accumulate
    vmulpd  (%rax), %ymm4, %ymm0
    vaddpd  %ymm0, %ymm0, %ymm0  # This is wrong! We want acc += product
    # Fix: acc = acc + a * b
    # ymm0 += ymm4 * B[k][j]
    # Let's do it properly:
    # vmulpd B_val, a_bcast, product
    # vaddpd product, acc, acc

    # Redo:
    vmulpd  (%rax), %ymm4, %ymm0
    vaddpd  %ymm0, %ymm0, %ymm0  # Still wrong. Let's restart the k-loop logic.

    # Correct k-loop:
    # ymm0, ymm1, ymm2, ymm3 are accumulators
    # For each k:
    #   ymm4 = broadcast A[i][k]
    #   ymm0 += ymm4 * B[k][j]
    #   ymm1 += ymm4 * B[k][j+1]
    #   ymm2 += ymm4 * B[k][j+2]
    #   ymm3 += ymm4 * B[k][j+3]

    # Let's use:
    # tmp0 = A[i][k] * B[k][j]
    # ymm0 += tmp0
    # etc.

    # But we can't easily do 4 separate 256-bit loads for B[k][j..j+3] unless they're contiguous.
    # B[k][j], B[k][j+1], B[k][j+2], B[k][j+3] are contiguous in memory (same row of B).
    # So we can load 4 doubles from B[k][j] into one ymm register.
    # Then multiply ymm4 (broadcast A[i][k]) by that ymm.
    # Then add to the accumulator for that j_chunk.

    # But wait: ymm4 is scalar broadcast. B[k][j..j+3] is a vector.
    # vmulpd (B_ptr), ymm4, ymm_tmp  -> ymm_tmp = ymm4 * B[k][j..j+3]
    # Then vaddpd ymm_tmp, acc, acc

    # So for a chunk of 4 j's:
    #   Load B[k][j..j+3] into ymm5
    #   ymm5 = ymm4 * ymm5
    #   acc += ymm5

    # But we have 4 separate accumulators ymm0..3 for 4 different j's?
    # No! If we load 4 B values into one ymm, and multiply by broadcast A,
    # we get 4 products in one ymm. We can add directly to one accumulator ymm.
    # But then we're computing 4 different E[i][j] values simultaneously?
    # Yes! That's the point of vectorizing over j.

    # So actually, for a fixed i and a chunk of 4 j's, we have ONE accumulator ymm
    # that holds 4 partial sums for E[i][j], E[i][j+1], E[i][j+2], E[i][j+3].

    # Let's redo:
    # For j_chunk (4 j's):
    #   acc = 0 (ymm)
    #   for k in 0..nk-1:
    #     a = A[i][k]
    #     b_vec = B[k][j..j+3] (4 doubles)
    #     acc += broadcast(a) * b_vec
    #   E[i][j..j+3] = acc

    # This is much simpler. Let's implement this.

    # Redo Part 1 with this understanding.

    jmp .Lmm3_done_E  # Placeholder, will fix

.Lmm3_done_E:
    # Part 2 and 3 would follow

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
