.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save tmp base pointer (passed in %r8) on the stack
    subq    $8, %rsp
    movq    %r8, %rbx            # %rbx = tmp
    movq    %rbx, (%rsp)         # save tmp_base

    # Load B, C, D from stack (after 6 pushes + 8 bytes = 56 bytes offset)
    movq    64(%rsp), %r10       # B
    movq    72(%rsp), %r11       # C
    movq    80(%rsp), %r8        # D

    # Move integer arguments to callee-saved registers
    movq    %rdi, %r12           # ni
    movq    %rsi, %r13           # nj
    movq    %rdx, %r14           # nk
    movq    %rcx, %r15           # nl

    # Move A to %rbp
    movq    %r9, %rbp            # A

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm4   # alpha
    vbroadcastsd  %xmm1, %ymm5   # beta

    ################################################################
    # Part 1: tmp = alpha * A * B
    ################################################################
    movq    %r12, %rcx           # i_counter = ni
    testq   %rcx, %rcx
    jz      .L_part1_done

.L_i_loop1:
    # %rbp = A_row_ptr, %rbx = tmp_row_ptr
    # Compute end of A row: A_row_ptr + nk*8
    leaq    (%rbp,%r14,8), %rdx  # %rdx = A_row_end

    # Number of vector chunks (4 doubles per chunk)
    movq    %r13, %rdi
    shrq    $2, %rdi             # %rdi = nj_chunks
    xorq    %rax, %rax           # %rax = j_chunk_byte_offset

.L_chunk_loop1:
    vxorpd  %ymm0, %ymm0, %ymm0  # clear accumulator

    movq    %rbp, %rsi           # %rsi = A_elem_ptr
    leaq    (%r10,%rax), %r9     # %r9 = B_row_ptr (B + j_chunk_offset)

.L_k_loop1:
    vbroadcastsd  (%rsi), %ymm1          # broadcast A[i][k]
    vmovupd       (%r9), %ymm2           # load B[k][j_chunk:j_chunk+4]
    vmulpd        %ymm1, %ymm2, %ymm3    # %ymm3 = A_scalar * B_vec
    vaddpd        %ymm3, %ymm0, %ymm0    # accumulate

    addq    $8, %rsi
    leaq    (%r9,%r13,8), %r9            # B_row_ptr += nj*8

    cmpq    %rdx, %rsi
    jl      .L_k_loop1

    vmulpd  %ymm4, %ymm0, %ymm0          # multiply by alpha
    vmovupd %ymm0, (%rbx,%rax)           # store to tmp

    addq    $32, %rax                    # next chunk offset (4*8)
    decq    %rdi
    jnz     .L_chunk_loop1

    # Remainder elements (nj % 4)
    movq    %r13, %rdi
    andq    $3, %rdi                     # %rdi = nj_rem
    testq   %rdi, %rdi
    jz      .L_remainder_done1

.L_remainder_loop1:
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rbp, %rsi
    leaq    (%r10,%rax), %r9

.L_k_loop1_scalar:
    vmovsd      (%rsi), %xmm1
    vmulsd      (%r9), %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    addq        $8, %rsi
    leaq        (%r9,%r13,8), %r9
    cmpq        %rdx, %rsi
    jl          .L_k_loop1_scalar

    vmulsd      %xmm4, %xmm0, %xmm0      # multiply by alpha
    vmovsd      %xmm0, (%rbx,%rax)
    addq        $8, %rax
    decq        %rdi
    jnz         .L_remainder_loop1

.L_remainder_done1:
    # Advance row pointers for next i
    leaq    (%rbp,%r14,8), %rbp          # A_row_ptr += nk*8
    leaq    (%rbx,%r13,8), %rbx          # tmp_row_ptr += nj*8

    decq    %rcx
    jnz     .L_i_loop1

.L_part1_done:
    # Restore tmp_base for Part 2
    movq    (%rsp), %rbx
    addq    $8, %rsp

    ################################################################
    # Part 2: D = beta * D + tmp * C
    ################################################################
    movq    %r12, %rcx           # i_counter = ni
    testq   %rcx, %rcx
    jz      .L_part2_done

.L_i_loop2:
    # %r8 = D_row_ptr, %rbx = tmp_row_ptr
    movq    %r15, %rdi
    shrq    $2, %rdi             # %rdi = nl_chunks
    xorq    %rax, %rax           # %rax = l_chunk_byte_offset

.L_chunk_loop2:
    vmovupd (%r8,%rax), %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0          # D_vec = beta * D

    movq    %rbx, %r9                    # %r9 = tmp_element_ptr
    movq    %r11, %r10                   # %r10 = C_row_ptr
    movq    %r13, %rsi                   # %rsi = j_counter = nj

.L_j_loop2:
    vbroadcastsd  (%r9), %ymm1
    vmovupd       (%r10,%rax), %ymm2
    vmulpd        %ymm1, %ymm2, %ymm3
    vaddpd        %ymm3, %ymm0, %ymm0

    addq    $8, %r9
    leaq    (%r10,%r15,8), %r10          # C_row_ptr += nl*8

    decq    %rsi
    jnz     .L_j_loop2

    vmovupd %ymm0, (%r8,%rax)            # store D_vec

    addq    $32, %rax
    decq    %rdi
    jnz     .L_chunk_loop2

    # Remainder elements (nl % 4)
    movq    %r15, %rdi
    andq    $3, %rdi                     # %rdi = nl_rem
    testq   %rdi, %rdi
    jz      .L_remainder_done2

.L_remainder_loop2:
    vmovsd  (%r8,%rax), %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0          # beta * D

    movq    %rbx, %r9
    movq    %r11, %r10
    movq    %r13, %rsi

.L_j_loop2_scalar:
    vmovsd      (%r9), %xmm1
    vmulsd      (%r10,%rax), %xmm1, %xmm1
    vaddsd      %xmm1, %xmm0, %xmm0
    addq        $8, %r9
    leaq        (%r10,%r15,8), %r10
    decq        %rsi
    jnz         .L_j_loop2_scalar

    vmovsd      %xmm0, (%r8,%rax)
    addq        $8, %rax
    decq        %rdi
    jnz         .L_remainder_loop2

.L_remainder_done2:
    # Advance row pointers for next i
    leaq    (%r8,%r15,8), %r8            # D_row_ptr += nl*8
    leaq    (%rbx,%r13,8), %rbx          # tmp_row_ptr += nj*8

    decq    %rcx
    jnz     .L_i_loop2

.L_part2_done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size mm2, .-mm2
