.section .text
.globl trmv
.type trmv, @function
# void trmv(long n, const double *L, const double *x, double *y)
# L is n x n lower triangular matrix (row-major), x and y are vectors of length n.
# Computes y = L * x.
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    # r8  = row index i
    # r9  = column index j
    # r10 = pointer to start of current row (L + i*n)
    # rax = temporary for address calculation
    # ymm0 = vector accumulator (4 doubles)
    # xmm3 = scalar accumulator for remainder
    # xmm1, ymm1, ymm2 = temporaries

    xor     %r8, %r8                # i = 0

.LoopRow:
    cmp     %r8, %rdi               # compare i with n
    jge     .Done                   # if i >= n, exit

    # Compute row_start = L + i * n * 8
    mov     %r8, %rax
    imul    %rdi, %rax              # rax = i * n
    lea     (%rsi,%rax,8), %r10     # r10 = L + i*n*8

    # Zero accumulators
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm3, %xmm3, %xmm3

    xor     %r9, %r9                # j = 0

.LoopVec:
    # Check if we have at least 4 elements remaining in this row (j+3 <= i)
    lea     3(%r9), %rax            # rax = j + 3
    cmp     %r8, %rax               # compare i (r8) with j+3 (rax) -> rax - r8
    jg      .LoopScalar             # if j+3 > i, go to scalar loop

    # Load 4 elements from L and x
    vmovupd (%r10,%r9,8), %ymm1
    vmovupd (%rdx,%r9,8), %ymm2
    # Multiply and accumulate
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    add     $4, %r9
    jmp     .LoopVec

.LoopScalar:
    # Process remaining elements (j <= i) one by one
    cmp     %r9, %r8                # compare j (r9) with i (r8) -> r8 - r9
    jl      .ReduceVector           # if i < j (j > i), done with this row

    movsd   (%r10,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm3
    inc     %r9
    jmp     .LoopScalar

.ReduceVector:
    # Horizontal sum of ymm0 (4 partial sums) into xmm0
    vhaddpd      %ymm0, %ymm0, %ymm0       # [a3+a2, a3+a2, a1+a0, a1+a0]
    vextractf128 $1, %ymm0, %xmm1          # High 128 bits (a3+a2)
    vaddsd       %xmm1, %xmm0, %xmm0       # xmm0[0] = (a1+a0) + (a3+a2)
    # Add scalar remainder
    addsd        %xmm3, %xmm0
    # Store result y[i]
    movsd        %xmm0, (%rcx,%r8,8)

    inc     %r8
    jmp     .LoopRow

.Done:
    ret

.size trmv, .-trmv
