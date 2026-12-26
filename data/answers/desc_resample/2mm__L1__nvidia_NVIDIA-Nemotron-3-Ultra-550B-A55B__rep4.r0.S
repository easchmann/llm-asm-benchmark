.text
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

    # Load stack arguments (B, C, D) - 7th, 8th, 9th integer args
    movq    56(%rsp), %r10      # B
    movq    64(%rsp), %r11      # C
    movq    72(%rsp), %r12      # D

    # Save nl (rcx) on stack because we'll use rcx for nj_vec in first multiplication
    pushq   %rcx

    # Registers after prologue:
    # rdi = ni, rsi = nj, rdx = nk, rcx = free (nl saved on stack)
    # xmm0 = alpha, xmm1 = beta
    # r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D
    # r13, r14, r15 free for loop counters

    # Broadcast alpha to ymm0 for first multiplication
    vbroadcastsd %xmm0, %ymm0
    # Zero vector for initialization
    vxorpd      %ymm1, %ymm1, %ymm1

    # Initialize row pointers for first multiplication
    movq        %r8, %rax            # tmp_row = tmp
    movq        %r9, %rbx            # A_row = A

    # Compute nj_vec = nj & -4 in rcx (rcx is free now)
    movq        %rsi, %rcx
    andq        $-4, %rcx            # rcx = nj_vec

    # First multiplication: tmp = alpha * A * B
    # i loop
    xorq        %r13, %r13           # i = 0
i_loop:
    # Zero tmp_row[0..nj-1]
    xorq        %r15, %r15           # j = 0
zero_vec:
    cmpq        %rcx, %r15
    jge         zero_rem
    vmovupd     %ymm1, (%rax, %r15, 8)
    addq        $4, %r15
    jmp         zero_vec
zero_rem:
    cmpq        %rsi, %r15
    jge         zero_done
    movq        $0, (%rax, %r15, 8)
    incq        %r15
    jmp         zero_rem
zero_done:

    # Initialize B_row = B
    movq        %r10, %rbp

    # k loop
    xorq        %r14, %r14           # k = 0
k_loop:
    cmpq        %rdx, %r14
    jge         k_loop_done

    # Load a = A_row[k] * alpha
    vmovsd      (%rbx, %r14, 8), %xmm2
    vmulsd      %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2       # ymm2 = broadcast(a)

    # j vector loop
    xorq        %r15, %r15
j_vec_loop:
    cmpq        %rcx, %r15
    jge         j_rem
    vmovupd     (%rbp, %r15, 8), %ymm3      # load B_row[j]
    vmovupd     (%rax, %r15, 8), %ymm4      # load tmp_row[j]
    vmulpd      %ymm3, %ymm2, %ymm5         # ymm5 = a * B
    vaddpd      %ymm5, %ymm4, %ymm4         # tmp += a * B
    vmovupd     %ymm4, (%rax, %r15, 8)      # store tmp
    addq        $4, %r15
    jmp         j_vec_loop
j_rem:
    cmpq        %rsi, %r15
    jge         j_done
    movsd       (%rbp, %r15, 8), %xmm3
    movsd       (%rax, %r15, 8), %xmm4
    mulsd       %xmm2, %xmm3, %xmm3
    addsd       %xmm3, %xmm4, %xmm4
    movsd       %xmm4, (%rax, %r15, 8)
    incq        %r15
    jmp         j_rem
j_done:

    incq        %r14
    addq        %rsi, %rbp           # B_row += nj
    jmp         k_loop
k_loop_done:

    # Next i
    incq        %r13
    addq        %rsi, %rax           # tmp_row += nj
    addq        %rdx, %rbx           # A_row += nk
    cmpq        %rdi, %r13
    jl          i_loop

    # Restore nl from stack
    popq        %rcx                 # rcx = nl

    # Second multiplication: D = beta * D + tmp * C
    # Broadcast beta to ymm1
    vbroadcastsd %xmm1, %ymm1

    # Compute nl_vec = nl & -4 in r9 (r9 is free after first multiplication)
    movq        %rcx, %r9
    andq        $-4, %r9             # r9 = nl_vec

    # Reset pointers
    movq        %r8, %rax            # tmp_row = tmp
    movq        %r12, %rbx           # D_row = D

    # i loop
    xorq        %r13, %r13           # i = 0
i_loop2:
    cmpq        %rdi, %r13
    jge         i_loop2_done

    # j_block loop (vectorized, 4 columns at a time)
    xorq        %r15, %r15           # j = 0
j_block_loop:
    cmpq        %r9, %r15
    jge         j_block_done

    # Load D_row[j] * beta into accumulator
    vmovupd     (%rbx, %r15, 8), %ymm4
    vmulpd      %ymm1, %ymm4, %ymm4       # acc = beta * D

    # k loop over nj
    xorq        %r14, %r14
    movq        %r11, %rbp           # C_row = C
k_loop2:
    cmpq        %rsi, %r14
    jge         k_loop2_done

    # t = tmp_row[k]
    vmovsd      (%rax, %r14, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2       # ymm2 = broadcast(t)

    # Load C_row[j]
    vmovupd     (%rbp, %r15, 8), %ymm3

    # acc += t * C
    vmulpd      %ymm2, %ymm3, %ymm5
    vaddpd      %ymm5, %ymm4, %ymm4

    incq        %r14
    addq        %rcx, %rbp           # C_row += nl
    jmp         k_loop2
k_loop2_done:

    # Store accumulator to D
    vmovupd     %ymm4, (%rbx, %r15, 8)

    addq        $4, %r15
    jmp         j_block_loop
j_block_done:

    # Scalar remainder for j (1-3 columns)
scalar_j_loop:
    cmpq        %rcx, %r15
    jge         scalar_j_done

    # Load D[i][j] * beta
    movsd       (%rbx, %r15, 8), %xmm4
    mulsd       %xmm1, %xmm4, %xmm4

    # k loop scalar
    xorq        %r14, %r14
    movq        %r11, %rbp
scalar_k_loop:
    cmpq        %rsi, %r14
    jge         scalar_k_done

    movsd       (%rax, %r14, 8), %xmm2    # t = tmp[i][k]
    movsd       (%rbp, %r15, 8), %xmm3    # c = C[k][j]
    mulsd       %xmm2, %xmm3, %xmm3
    addsd       %xmm3, %xmm4, %xmm4

    incq        %r14
    addq        %rcx, %rbp
    jmp         scalar_k_loop
scalar_k_done:

    movsd       %xmm4, (%rbx, %r15, 8)

    incq        %r15
    jmp         scalar_j_loop
scalar_j_done:

    # Next i
    incq        %r13
    addq        %rsi, %rax           # tmp_row += nj
    addq        %rcx, %rbx           # D_row += nl
    jmp         i_loop2
i_loop2_done:

    # Epilogue: restore callee-saved registers
    popq        %r15
    popq        %r14
    popq        %r13
    popq        %r12
    popq        %rbp
    popq        %rbx
    ret

.size mm2, .-mm2
