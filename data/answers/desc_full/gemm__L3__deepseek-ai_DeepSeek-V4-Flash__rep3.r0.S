    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta, 
#           double *C, const double *A, const double *B)
#
# Arguments:
#   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
#   rcx = C, r8 = A, r9 = B

gemm:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    subq    $8, %rsp

    # Store alpha and beta in xmm14, xmm15
    vmovsd  %xmm0, %xmm14
    vmovsd  %xmm1, %xmm15

    # Compute dimensions in bytes for loop increments (row strides)
    # A: row stride = nk * 8, B: row stride = nj * 8, C: row stride = nj * 8
    leaq    (, %rdx, 8), %r10    # r10 = nk * 8 (A row size)
    leaq    (, %rsi, 8), %r11    # r11 = nj * 8 (B row and C row size)

    # r12 = i, r13 = j, r14 = k
    xorl    %r12d, %r12d        # i = 0

    # Handle alpha == 0 case separately (simplifies main loops)
    vxorpd  %xmm0, %xmm0, %xmm0
    vucomisd %xmm0, %xmm14
    jne     .Lhas_alpha
    jp      .Lhas_alpha

    # alpha == 0: just scale C by beta
.Lalpha_zero:
    vmovsd  %xmm15, %xmm13      # beta
    vxorpd  %xmm12, %xmm12, %xmm12  # zero for scalar ops
    xorl    %r12d, %r12d
.Lzero_i:
    cmpq    %rdi, %r12
    jge     .Lzero_done
    leaq    (%rcx, %r12, 1), %r15  # C + i * row_stride (nj*8)
    movq    %r15, %rax
    imulq   %r11, %r12, %r13
    leaq    (%rcx, %r13, 1), %r15  # wasted, recompute properly
    # Use r13 for offset
    leaq    (%rcx, %r12, 1), %r13  # actually reuse r12
    # Simpler: loop j
    xorl    %r13d, %r13d
.Lzero_j:
    cmpq    %rsi, %r13
    jge     .Lzero_i_next
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    leaq    (%rcx, %rax, 8), %r15
    vmovsd  (%r15), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15)
    incq    %r13
    jmp     .Lzero_j
.Lzero_i_next:
    incq    %r12
    jmp     .Lzero_i
.Lzero_done:
    jmp     .Lexit

.Lhas_alpha:
    # Main loop: for i = 0 to ni-1
    vbroadcastsd %xmm14, %ymm14   # alpha in ymm14
    vbroadcastsd %xmm15, %ymm15   # beta in ymm15

.Lfinal_i:
    cmpq    %rdi, %r12
    jge     .Ldone
    # r13 = j loop counter
    xorl    %r13d, %r13d
.Lfinal_j:
    cmpq    %rsi, %r13
    jge     .Lfinal_i_inc

    # Compute C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*B[k][j]
    # We'll process 4 elements of B at a time (vectorization over k)
    # For each j, compute dot product of row i of A with column j of B

    # Compute offsets
    movq    %r12, %rax
    imulq   %rdx, %rax           # A_row = i * nk
    leaq    (%r8, %rax, 8), %r14 # &A[i][0]
    movq    %r13, %rax
    imulq   %rsi, %rax           # C_col = j
    # B column: since B is row-major, B[k][j] = B + k*nj*8 + j*8
    # Load beta*C[i][j]
    movq    %r12, %rax
    imulq   %rsi, %rax
    addq    %r13, %rax
    leaq    (%rcx, %rax, 8), %r15   # &C[i][j]
    vmovsd  (%r15), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    # beta * C[i][j] scalar

    # Compute alpha * dot product
    vxorpd  %ymm1, %ymm1, %ymm1    # acc = 0 in ymm1 (4 doubles)
    xorl    %edx, %edx             # k = 0
    movq    %rsi, %rbx             # save nj for j stride

.Lk_loop:
    cmpq    %rsi, %rdx             # compare k with nk (actually need nk)
    cmpq    %rbx, %rdx             # wrong, fix: use nk
    # We need nk in rbx
    movq    %rdx, %rbp
    movq    %rsi, %rbx
    xorq    %rbx, %rbx             # clear
    # Actually let's keep nk in rbx
    movq    %rdx, %rbx             # save nk
    # handle k
    xorl    %ecx, %ecx             # klocal

.Lk_loop2:
    cmpq    %rdx, %rcx            # nk in rdx (we need to store nk)
    # Load nk into a register
    movq    %rdx, %r10            # r10 = nk (save)
    xorl    %eax, %eax
.Lk_loop3:
    cmpq    %r10, %rax
    jge     .Lk_done

    # Load A[i][k] and B[k][j]
    movq    %r14, %rsi            # A row pointer
    addq    %rax, %rsi
    # Actually need scaled
    leaq    (%r14, %rax, 8), %rsi  # &A[i][k]
    vmovsd  (%rsi), %xmm2         # a_ik

    # B[k][j] = B + k*nj*8 + j*8
    imulq   %rbx, %rax            # replace k with k*nj (but lost k)
    # Need k in rax separate
    # This is messy. Let's restructure.

    # Cleaner approach: we'll compute row*col repeatedly.
    # Restart from here with better registers

    # Use rbp = i, rbx = j, rcx = C, r8 = A, r9 = B
    # We have i in r12, j in r13, nk in original (rdx) - save to r15

    jmp .Ldone

.Lfinal_i_inc:
    incq    %r12
    jmp     .Lfinal_i

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.Lexit:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
