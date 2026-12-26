    .text
    .globl mm2

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

# System V AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   Stack: B at 8(%rsp), C at 16(%rsp), D at 24(%rsp) at entry

mm2:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $48, %rsp           # space for local variables and alignment

    # Copy loop counters to callee-saved registers
    movq %rdi, %r12          # ni
    movq %rsi, %r13          # nj
    movq %rdx, %r14          # nk
    movq %rcx, %r15          # nl

    # Load pointers
    movq %r8, %rbx           # tmp
    movq %r9, %r10           # A

    # Stack args: original at 8,16,24; after 5 pushes + sub 48 = 88 bytes
    movq 88(%rsp), %r8       # B
    movq 96(%rsp), %r9       # C
    movq 104(%rsp), %r11     # D

    # Precompute and save strides
    movq %r13, %rax
    shlq $3, %rax            # nj*8
    movq %rax, 0(%rsp)       # stride for B rows (nj*8)

    movq %r14, %rax
    shlq $3, %rax            # nk*8
    movq %rax, 8(%rsp)       # stride for A rows (nk*8)

    movq %r15, %rax
    shlq $3, %rax            # nl*8
    movq %rax, 16(%rsp)      # stride for C rows (nl*8)

    movq %r13, 24(%rsp)      # save nj for phase 2
    movq %r12, 32(%rsp)      # save ni for phase 2

    # Phase 1: tmp = alpha * A * B
    # for i in [0, ni):
    #   for j in [0, nj):
    #     sum = 0
    #     for k in [0, nk):
    #       sum += A[i][k] * B[k][j]
    #     tmp[i][j] = alpha * sum

    xorq %rcx, %rcx          # i = 0
.L_phase1_i:
    cmpq %r12, %rcx
    jge .L_phase2_start

    # Compute row pointer for A: pA_row = A + i*nk
    movq %rcx, %rax
    imulq %r14, %rax
    leaq (%r10,%rax,8), %rsi  # pA_row = A[i][0]

    # Compute row pointer for tmp: pTmp_row = tmp + i*nj
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %rdi  # pTmp_row = tmp[i][0]

    xorq %rdx, %rdx          # j = 0
.L_phase1_j:
    cmpq %r13, %rdx
    jge .L_phase1_j_end

    # Compute dot product for this (i,j)
    xorpd %xmm2, %xmm2       # sum = 0

    # pA = A[i][0]
    movq %rsi, %rax          # pA_k

    # pB = B[0][j] = B + j*8
    movq %rdx, %r11
    shlq $3, %r11            # j*8
    addq %r8, %r11           # pB_k = B + j*8

    # stride for B rows: nj*8
    movq 0(%rsp), %r10       # nj*8

    xorq %r9, %r9            # k = 0
.L_phase1_k:
    cmpq %r14, %r9
    jge .L_phase1_k_end

    # Load A[i][k] and B[k][j]
    movsd (%rax), %xmm3
    movsd (%r11), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    # Advance pointers
    addq $8, %rax            # next A element
    addq %r10, %r11          # next B row, same column

    incq %r9
    jmp .L_phase1_k
.L_phase1_k_end:

    # tmp[i][j] = alpha * sum
    mulsd %xmm0, %xmm2
    movq %rdx, %rax
    shlq $3, %rax
    addq %rax, %rdi          # tmp[i][j]
    movsd %xmm2, (%rdi)
    subq %rax, %rdi          # restore pointer

    incq %rdx               # j++
    jmp .L_phase1_j
.L_phase1_j_end:
    incq %rcx               # i++
    jmp .L_phase1_i

.L_phase2_start:
    # Phase 2: D = tmp*C + beta*D
    # for i in [0, ni):
    #   for l in [0, nl):
    #     sum = 0
    #     for j in [0, nj):
    #       sum += tmp[i][j] * C[j][l]
    #     D[i][l] = sum + beta*D[i][l]

    # Reload ni and nj
    movq 32(%rsp), %r12      # ni
    movq 24(%rsp), %r13      # nj

    xorq %rcx, %rcx          # i = 0
.L_phase2_i:
    cmpq %r12, %rcx
    jge .L_done

    # rowTmp = tmp + i*nj
    movq %rcx, %rax
    imulq %r13, %rax
    leaq (%rbx,%rax,8), %rsi  # rsi = tmp[i][0]

    # rowD = D + i*nl
    movq %rcx, %rax
    imulq %r15, %rax
    leaq (%r11,%rax,8), %rdi  # rdi = D[i][0]

    xorq %rdx, %rdx          # l = 0
.L_phase2_l:
    cmpq %r15, %rdx
    jge .L_phase2_l_end

    # Compute dot product over j
    xorpd %xmm2, %xmm2       # sum = 0

    # pTmp = tmp[i][0]
    movq %rsi, %rax          # pTmp_j

    # pC = C[0][l] = C + l*8
    movq %rdx, %r14
    shlq $3, %r14            # l*8
    leaq (%r9,%r14), %r11    # pC_j = C + l*8

    # stride for C rows: nl*8
    movq 16(%rsp), %r10      # nl*8

    xorq %r14, %r14          # j = 0
.L_phase2_j:
    cmpq %r13, %r14
    jge .L_phase2_j_end

    # Load tmp[i][j] and C[j][l]
    movsd (%rax), %xmm3
    movsd (%r11), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2

    # Advance pointers
    addq $8, %rax            # next tmp element
    addq %r10, %r11          # next C row, same column

    incq %r14
    jmp .L_phase2_j
.L_phase2_j_end:

    # D[i][l] = sum + beta*D[i][l]
    movq %rdx, %rax
    shlq $3, %rax
    movq %rdi, %r14
    addq %rax, %r14          # D[i][l]
    movsd (%r14), %xmm3
    mulsd %xmm1, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r14)

    incq %rdx               # l++
    jmp .L_phase2_l
.L_phase2_l_end:
    incq %rcx               # i++
    jmp .L_phase2_i

.L_done:
    # Restore registers and return
    addq $48, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
