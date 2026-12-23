.globl gemm
.text

gemm:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save arguments in callee-saved registers
    movq %rdi, %rbx          # rbx = ni
    movq %rsi, %rbp          # rbp = nj
    movq %rdx, %r12          # r12 = nk
    movsd %xmm0, %xmm10      # xmm10 = alpha
    movsd %xmm1, %xmm11      # xmm11 = beta
    movq %rcx, %r13          # r13 = C base pointer
    movq %r8, %r14           # r14 = A base pointer
    movq %r9, %r15           # r15 = B base pointer

    # No alignment assumptions: use unaligned AVX moves

    # Outer loop over i
    xorl %eax, %eax          # i = 0
.loop_i:
    cmpq %rbx, %rax          # while (i < ni)
    jge .end_i

    # Compute row pointers
    imulq %r12, %rax, %rdx   # rdx = i * nk (used for A)
    imulq %rbp, %rax, %rcx   # rcx = i * nj (used for C)
    leaq (%r14,%rdx,8), %rsi   # rsi = A + i*nk*8 (A_row)
    leaq (%r13,%rcx,8), %rdi   # rdi = C + i*nj*8 (C_row)

    # j loop: vectorized in blocks of 4
    xorl %r8d, %r8d          # j = 0

.loop_j_vec:
    # if j+4 <= nj, vector block
    leaq 4(%r8), %r9
    cmpq %rbp, %r9
    jg .loop_j_scalar

    # Zero accumulator ymm0
    vxorpd %ymm0, %ymm0, %ymm0

    # k loop
    xorl %ecx, %ecx          # k = 0
.loop_k_vec:
    cmpq %r12, %rcx
    jge .end_k_vec

    # load a = A_row[k]
    movsd (%rsi,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # load B[k*nj + j .. j+3]
    # Address = B + (k*nj + j)*8
    imulq %rbp, %rcx, %r10   # r10 = k*nj
    addq %r8, %r10           # + j
    vmovupd (%r15,%r10,8), %ymm2

    # accumulate: ymm0 += ymm1 * ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq %rcx
    jmp .loop_k_vec
.end_k_vec:

    # multiply alpha * sum
    vbroadcastsd %xmm10, %ymm10
    vmulpd %ymm10, %ymm0, %ymm0

    # load C_row[j..j+3], multiply by beta, add
    vbroadcastsd %xmm11, %ymm11
    vmovupd (%rdi,%r8,8), %ymm3
    vmulpd %ymm11, %ymm3, %ymm3
    vaddpd %ymm0, %ymm3, %ymm3

    # store back
    vmovupd %ymm3, (%rdi,%r8,8)

    addq $4, %r8
    jmp .loop_j_vec

.loop_j_scalar:
    cmpq %rbp, %r8
    jge .end_j

    # scalar dot product for C[i][j]
    xorpd %xmm0, %xmm0       # sum = 0.0
    xorl %ecx, %ecx          # k = 0
.loop_k_scalar:
    cmpq %r12, %rcx
    jge .end_k_scalar

    # load a = A_row[k]
    movsd (%rsi,%rcx,8), %xmm1
    # load B[k*nj + j]
    imulq %rbp, %rcx, %r10
    addq %r8, %r10
    movsd (%r15,%r10,8), %xmm2
    # sum += a * b
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %rcx
    jmp .loop_k_scalar
.end_k_scalar:

    # C_val = alpha*sum + beta*C
    movsd (%rdi,%r8,8), %xmm1
    mulsd %xmm11, %xmm1      # beta*C
    mulsd %xmm10, %xmm0      # alpha*sum
    addsd %xmm1, %xmm0
    movsd %xmm0, (%rdi,%r8,8)

    incq %r8
    jmp .loop_j_scalar
.end_j:

    incq %rax
    jmp .loop_i
.end_i:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
