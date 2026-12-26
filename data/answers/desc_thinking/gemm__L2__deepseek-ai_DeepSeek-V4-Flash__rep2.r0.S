.globl gemm
.text

# void gemm(long ni, long nj, long nk, double alpha, double beta, double *C, const double *A, const double *B)
# rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta, rcx = C, r8 = A, r9 = B
# We'll use r10, r11, rax, rbx, r12, r13, r14, r15 as scratch registers
# Stack: local variables will be stored in red zone or pushed

gemm:
    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                 # alignment

    # Move parameters to callee-saved registers to free up arg regs
    movq    %rdi, %r12               # ni
    movq    %rsi, %r13               # nj
    movq    %rdx, %r14               # nk
    movsd   %xmm0, %xmm4             # alpha
    movsd   %xmm1, %xmm5             # beta
    movq    %rcx, %r15               # C
    # A stays in r8, B stays in r9 but we'll need to use them as base pointers, so keep them in r10, r11
    movq    %r8, %r10                # A
    movq    %r9, %r11                # B

    # Broadcast alpha and beta to ymm registers for use
    vbroadcastsd %xmm4, %ymm6        # ymm6 = alpha
    vbroadcastsd %xmm5, %ymm7        # ymm7 = beta

    # Prepare row/column counters
    xorq    %rbx, %rbx               # i = 0
outer_loop_i:
    cmpq    %r12, %rbx
    jge     .end_all

    xorq    %rax, %rax               # j = 0
outer_loop_j:
    cmpq    %r13, %rax
    jge     .next_i

    # For this (i,j), compute dot product:
    # acc = 0.0
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulators for 4 doubles
    vxorpd  %ymm1, %ymm1, %ymm1

    xorq    %rcx, %rcx               # k = 0
    # pointers: a_ptr = A + i*nk, b_ptr = B + k*nj (will increment)
    movq    %r10, %rdx                # a_ptr = A
    imulq   %r14, %rbx, %rdi          # i*nk (in rdi)
    addq    %rdi, %rdx                # a_ptr = A + i*nk

inner_k_loop:
    cmpq    %r14, %rcx
    jge     .after_k

    # Load 4 doubles from A (assuming alignment, but not required)
    vmovupd (%rdx), %ymm2            # load A[i][k..k+3]

    # Load 4 doubles from B (B[k][j..j+3] -> B row k, col j)
    # B row k starts at B + k*nj + j
    movq    %r11, %rsi
    imulq   %r13, %rcx, %rdi         # k*nj
    addq    %rdi, %rsi
    addq    %rax, %rsi               # + j
    vmovupd (%rsi), %ymm3             # load B[k][j..j+3]

    # FMA: ymm0 += ymm2 * ymm3 (unrolled pair)
    vfmadd231pd %ymm2, %ymm3, %ymm0
    # We could do second unroll but for simplicity just one per iteration.
    
    # Next k: increment pointers by 4 (one row of A step is 1, but we're taking 4 elements of A row)
    addq    $32, %rdx                # advance A by 4 doubles
    addq    $4, %rcx                 # k += 4

    jmp     inner_k_loop

.after_k:
    # Sum the four lanes of ymm0 into a scalar in xmm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddsd  %xmm1, %xmm0, %xmm0

    # Now xmm0 = alpha * dot + beta * C[i][j]
    # Load C[i][j]
    movq    %r15, %rdi
    imulq   %r13, %rbx, %rsi         # i*nj
    addq    %rsi, %rdi               # C + i*nj
    addq    %rax, %rdi               # + j
    movsd   (%rdi), %xmm1            # C_ij

    # result = alpha*dot + beta*C_ij
    vmulsd  %xmm0, %xmm4, %xmm0      # alpha * dot
    vmulsd  %xmm1, %xmm5, %xmm1      # beta * C_ij
    vaddsd  %xmm1, %xmm0, %xmm0

    # Store result back
    movsd   %xmm0, (%rdi)

    addq    $1, %rax                 # j++
    jmp     outer_loop_j

.next_i:
    incq    %rbx
    jmp     outer_loop_i

.end_all:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
