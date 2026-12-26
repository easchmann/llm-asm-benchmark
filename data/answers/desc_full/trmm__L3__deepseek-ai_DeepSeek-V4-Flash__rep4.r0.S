    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# A: unit lower triangular, row-major, m x m (only below diagonal used)
# B: input/output, row-major, m x n
# Computes B = alpha * A^T * B

trmm:
    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbp
    subq $8, %rsp          # align stack

    movq %rdi, %r12        # m
    movq %rsi, %r13        # n
    movq %rdx, %xmm3       # alpha (in xmm0 normally, but save)
    # We use xmm3 for alpha copy

    movq %rcx, %r14        # A
    movq %r8, %r15         # B

    # Loop over rows of B (i = 0 .. m-1)
    xorq %rbx, %rbx        # i = 0
.Lrow_loop:
    cmpq %r12, %rbx
    jge .Ldone

    # Compute i*n offset for B row
    movq %r13, %rax
    imulq %rbx, %rax       # i*n
    leaq (%r15,%rax,8), %r9   # B_row = B + i*n

    # For j = i+1 .. m-1: C[i][*] += A[j][i] * B[j][*]
    leaq 1(%rbx), %rcx      # j_start = i+1
    cmpq %r12, %rcx
    jge .Lnext_i            # if i+1 >= m, skip

    # Column index i in A: element (j,i) at j*m + i
    movq %r12, %rax
    imulq %rcx, %rax        # (i+1)*m
    addq %rbx, %rax
    leaq (%r14,%rax,8), %r10 # ptr to A[i+1][i]

    # B_j = B + j*n
    leaq (%r15,8), %r11     # start B row 1 (j=1)
    # But we will compute each j

.Lj_loop:
    # Load A[j][i] (scalar)
    movsd (%r10), %xmm0      # A_j_i
    mulpd %xmm3, %xmm0       # alpha*A_j_i (broadcast to XMM? Better scalar)
    # We'll work across n columns, using vector extension if n >= 2

    # For k in 0..n-1: B_row[k] += alpha * A[j][i] * B_j[k]
    # Vectorized: use AVX for 4 doubles at a time (but handle remainder)
    movq %r13, %rax          # n
    shrq $2, %rax            # n/4
    testq %rax, %rax
    je .Lscalar_rest

    # vectorized j loop over n (4 at a time)
    movq %rax, %rbp          # count4
    movq %r9, %rdi           # dest = B_row
    leaq (%r15,%rcx,8), %rsi # src = B + j*n
    # Precompute j*n? We'll set rsi inside loop

.Lvec_loop:
    movapd 0(%rdi), %xmm1
    movapd 16(%rdi), %xmm2
    movapd 0(%rsi), %xmm4
    movapd 16(%rsi), %xmm5
    vbroadcastsd %xmm0, %ymm0
    vmulpd 0(%rsi), %ymm0, %ymm6
    vmulpd 16(%rsi), %ymm0, %ymm7
    vaddpd %ymm6, %ymm1, %ymm1
    vaddpd %ymm7, %ymm2, %ymm2
    vmovapd %ymm1, 0(%rdi)
    vmovapd %ymm2, 16(%rdi)

    addq $32, %rdi
    addq $32, %rsi
    decq %rbp
    jnz .Lvec_loop

    # Remaining elements (n % 4)
    movq %r13, %rax
    andq $3, %rax
    testq %rax, %rax
    je .Lnext_j

.Lscalar_rest:
    # Fallback scalar loop over remaining columns
    movq %rax, %rbp
.Lscalar_loop:
    movsd (%rsi), %xmm4
    mulsd %xmm0, %xmm4
    addsd (%rdi), %xmm4
    movsd %xmm4, (%rdi)
    addq $8, %rdi
    addq $8, %rsi
    decq %rbp
    jnz .Lscalar_loop

.Lnext_j:
    # Advance to next j
    incq %rcx
    cmpq %r12, %rcx
    jge .Lnext_i

    # Update A pointer: next row, same column
    addq $8, %r10            # A_next = A + (j)*m + i? Actually after inc j, need +m
    # Better: recompute
    movq %r12, %rax
    imulq %rcx, %rax
    addq %rbx, %rax
    leaq (%r14,%rax,8), %r10
    # Update B pointer for new j
    leaq (%r15,%rcx,8), %r11
    movq %r9, %rdi
    leaq (%r15,%rcx,8), %rsi
    jmp .Lj_loop

.Lnext_i:
    incq %rbx
    jmp .Lrow_loop

.Ldone:
    addq $8, %rsp
    popq %rbp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

    .size trmm, .-trmm
