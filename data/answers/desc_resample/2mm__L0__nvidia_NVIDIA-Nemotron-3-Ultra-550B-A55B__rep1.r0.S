# mm2.S - x86-64 implementation of mm2 using AVX2
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)

.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load integer arguments from registers (System V AMD64 calling convention)
    # rdi = ni, rsi = nj, rdx = nk, rcx = nl
    # r8  = tmp, r9 = A
    # xmm0 = alpha, xmm1 = beta
    # B, C, D are on the stack at 8(%rsp), 16(%rsp), 24(%rsp) relative to the original rsp.
    # After pushing 6 registers, original rsp is at %rsp + 48.
    movq    56(%rsp), %r10        # B
    movq    64(%rsp), %r11        # C
    movq    72(%rsp), %r8         # D

    # Move register arguments to callee-saved registers for preservation
    movq    %rdi, %r15            # ni
    movq    %rsi, %r14            # nj
    movq    %rdx, %r13            # nk
    movq    %rcx, %r12            # nl
    movq    %r8, %rbx             # tmp (but r8 now holds D! Save tmp first)
    movq    %r9, %rbp             # A

    # Now reload B, C, D from stack (already done above into r10, r11, r8)
    # r10 = B, r11 = C, r8 = D

    # Broadcast alpha and beta to YMM registers for vectorized scaling
    vmovsd  %xmm0, %xmm2          # alpha
    vbroadcastsd %xmm2, %ymm2     # ymm2 = [alpha, alpha, alpha, alpha]
    vmovsd  %xmm1, %xmm3          # beta
    vbroadcastsd %xmm3, %ymm3     # ymm3 = [beta, beta, beta, beta]

    # ------------------------------------------------------------
    # Part 1: tmp = alpha * A * B
    # tmp (ni x nj), A (ni x nk), B (nk x nj)
    # ------------------------------------------------------------

    # Save registers that we will repurpose in Part 1
    pushq   %r8                   # save D base (r8)
    pushq   %r11                  # save C base (r11)
    pushq   %r15                  # save ni (r15) so we can use r15 as loop counter

    # Set up pointers for Part 1
    movq    %rbx, %r9             # tmp_row_ptr = tmp base
    movq    %rbp, %r8             # A_row_ptr = A base
    # r10 = B_base, r13 = nk, r14 = nj, r15 = ni (will be used as i counter)

    # Initialize i counter from ni (saved on stack, now in r15 after push? Actually we pushed r15, so r15 still holds ni)
    # We'll use r15 as the i loop counter (decrementing).
    testq   %r15, %r15
    jz      .Lpart1_done

.Lpart1_i_loop:
    # Process full chunks of 4 columns (nj/4)
    movq    %r14, %rax
    shrq    $2, %rax              # rax = nj / 4 (number of full chunks)
    movq    %r14, %r11
    andq    $3, %r11              # r11 = nj % 4 (remainder columns)

    testq   %rax, %rax
    jz      .Lpart1_remainder

    # Set up pointers for first chunk
    movq    %r9, %rsi             # tmp_chunk_ptr = tmp_row_ptr
    movq    %r10, %rdi            # B_chunk_start = B_base

.Lpart1_chunk_loop:
    # Zero accumulator
    vxorpd  %ymm4, %ymm4, %ymm4

    # Loop over k (0 .. nk-1) using downward counter
    movq    %r13, %rcx            # rcx = nk
    movq    %rdi, %rdx            # rdx = B_row_ptr (starts at B_chunk_start)
    jmp     .Lpart1_k_loop_check

.Lpart1_k_loop:
    decq    %rcx                  # rcx = k index (nk-1 .. 0)
    # Broadcast A[i,k]
    vbroadcastsd (%r8, %rcx, 8), %ymm1
    # Load B[k, j:j+3] and multiply-add
    vmulpd  (%rdx), %ymm1, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    # Advance B_row_ptr by nj*8 (next row of B)
    lea     (%rdx, %r14, 8), %rdx

.Lpart1_k_loop_check:
    testq   %rcx, %rcx
    jnz     .Lpart1_k_loop

    # Scale by alpha and store to tmp
    vmulpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi)

    # Advance to next chunk (4 columns = 32 bytes)
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .Lpart1_chunk_loop

.Lpart1_remainder:
    # Handle remaining 1-3 columns (r11 = remainder count)
    testq   %r11, %r11
    jz      .Lpart1_i_next

    # rsi = tmp address for first remainder column (already at correct position after chunk loop)
    # rdi = B address for first remainder column (k=0)
    movq    %r11, %rcx            # rcx = remainder count

.Lpart1_rem_loop:
    vxorpd  %xmm4, %xmm4, %xmm4   # sum = 0
    movq    %rdi, %rax            # rax = B_row_ptr for this column (k=0)
    movq    %r13, %rdx            # rdx = k counter (nk)
    testq   %rdx, %rdx
    jz      .Lpart1_rem_k_done

.Lpart1_rem_k_loop:
    decq    %rdx                  # rdx = k index (nk-1 .. 0)
    vmovsd  (%r8, %rdx, 8), %xmm5 # A[i,k]
    vmulsd  %xmm0, %xmm5, %xmm5   # alpha * A[i,k]
    vmulsd  (%rax), %xmm5, %xmm5  # * B[k,j]
    vaddsd  %xmm5, %xmm4, %xmm4   # accumulate
    lea     (%rax, %r14, 8), %rax # B_row_ptr += nj*8
    testq   %rdx, %rdx
    jnz     .Lpart1_rem_k_loop

.Lpart1_rem_k_done:
    vmovsd  %xmm4, (%rsi)         # store to tmp
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lpart1_rem_loop

.Lpart1_i_next:
    # Advance to next row of tmp and A
    lea     (%r9, %r14, 8), %r9   # tmp_row_ptr += nj*8
    lea     (%r8, %r13, 8), %r8   # A_row_ptr += nk*8
    decq    %r15
    jnz     .Lpart1_i_loop

.Lpart1_done:
    # Restore saved registers
    popq    %r15                  # restore ni
    popq    %r11                  # restore C base
    popq    %r8                   # restore D base

    # ------------------------------------------------------------
    # Part 2: D = beta * D + tmp * C
    # D (ni x nl), tmp (ni x nj), C (nj x nl)
    # ------------------------------------------------------------

    # Set up pointers for Part 2
    movq    %r8, %r9              # D_row_ptr = D base
    movq    %rbx, %r10            # tmp_row_ptr = tmp base
    # r11 = C_base, r12 = nl, r14 = nj, r15 = ni (i counter)
    # beta is in xmm1, ymm3 = [beta, beta, beta, beta]

    testq   %r15, %r15
    jz      .Lpart2_done

.Lpart2_i_loop:
    # Process full chunks of 4 columns (nl/4)
    movq    %r12, %rax
    shrq    $2, %rax              # rax = nl / 4
    movq    %r12, %r13
    andq    $3, %r13              # r13 = nl % 4 (remainder)

    testq   %rax, %rax
    jz      .Lpart2_remainder

    # Set up pointers for first chunk
    movq    %r9, %rsi             # D_chunk_ptr = D_row_ptr
    movq    %r11, %rdi            # C_chunk_start = C_base

.Lpart2_chunk_loop:
    # Load D values and multiply by beta
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4   # ymm4 = beta * D

    # Loop over k (0 .. nj-1) using downward counter
    movq    %r14, %rcx            # rcx = nj
    movq    %rdi, %rdx            # rdx = C_row_ptr (starts at C_chunk_start)
    jmp     .Lpart2_k_loop_check

.Lpart2_k_loop:
    decq    %rcx                  # rcx = k index (nj-1 .. 0)
    # Load tmp[i,k] and broadcast
    vmovsd  (%r10, %rcx, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    # Load C[k, j:j+3] and multiply-add
    vmulpd  (%rdx), %ymm1, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    # Advance C_row_ptr by nl*8 (next row of C)
    lea     (%rdx, %r12, 8), %rdx

.Lpart2_k_loop_check:
    testq   %rcx, %rcx
    jnz     .Lpart2_k_loop

    # Store result to D
    vmovupd %ymm4, (%rsi)

    # Advance to next chunk
    addq    $32, %rsi
    addq    $32, %rdi
    decq    %rax
    jnz     .Lpart2_chunk_loop

.Lpart2_remainder:
    # Handle remaining 1-3 columns (r13 = remainder count)
    testq   %r13, %r13
    jz      .Lpart2_i_next

    movq    %r13, %rax            # rax = remainder count

.Lpart2_rem_loop:
    # Load D value and multiply by beta
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4   # beta * D (xmm1 = beta)

    # Loop over k
    movq    %r14, %rdx            # rdx = k counter (nj)
    movq    %rdi, %rcx            # rcx = C_row_ptr for this column (k=0)
    testq   %rdx, %rdx
    jz      .Lpart2_rem_k_done

.Lpart2_rem_k_loop:
    decq    %rdx                  # rdx = k index (nj-1 .. 0)
    vmovsd  (%r10, %rdx, 8), %xmm5 # tmp[i,k]
    vmulsd  (%rcx), %xmm5, %xmm5  # tmp[i,k] * C[k,j]
    vaddsd  %xmm5, %xmm4, %xmm4
    lea     (%rcx, %r12, 8), %rcx # C_row_ptr += nl*8
    testq   %rdx, %rdx
    jnz     .Lpart2_rem_k_loop

.Lpart2_rem_k_done:
    vmovsd  %xmm4, (%rsi)         # store to D
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .Lpart2_rem_loop

.Lpart2_i_next:
    # Advance to next row of D and tmp
    lea     (%r9, %r12, 8), %r9   # D_row_ptr += nl*8
    lea     (%r10, %r14, 8), %r10 # tmp_row_ptr += nj*8
    decq    %r15
    jnz     .Lpart2_i_loop

.Lpart2_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
