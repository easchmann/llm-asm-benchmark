    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save parameters in callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # B
    vmovsd  %xmm0, -8(%rbp)     # save alpha

    # Broadcast alpha into all lanes for vector ops
    vbroadcastsd -8(%rbp), %ymm14

    # Process columns in blocks for n (outer loop over columns)
    xorq    %r10, %r10          # col = 0
.Lcol_loop:
    cmpq    %r13, %r10
    jge     .Ldone

    # Process rows for this column
    # For each row i from 0 to m-1:
    #   result[i] = alpha * (sum_{k>=i} A[k][i] * B[k][col])
    #   Note: A is unit lower triangular, so A[i][i] = 1 (ignored)
    #   A[k][i] is only nonzero for k > i (lower triangular, stored in column i below diagonal)

    # Process in blocks of rows for better cache usage
    xorq    %r11, %r11          # row block start
.Lrow_block:
    # Process 4 rows at a time when possible
    movq    %r12, %rax
    subq    %r11, %rax
    cmpq    $4, %rax
    jl      .Lless_than_4

    # Process 4 rows: r11, r11+1, r11+2, r11+3
    # Use ymm registers to hold 2 columns worth of data (since we process 4 rows, we can use 2 ymm regs for 4 doubles)
    # Actually simpler: process 2 columns at a time with 2 rows each, or use 4 doubles per ymm register for 2 rows x 2 cols

    # We'll process this block in sub-blocks of 2 rows for simplicity
    leaq    (%r14,%r11,8), %rax    # A row start for row block
    leaq    (%r15,%r11,8), %rbx    # B row start

    # Process row r11 and r11+1
    # Initialize accumulators
    vxorpd  %ymm0, %ymm0, %ymm0   # acc for rows 0,1 (two doubles)
    vxorpd  %ymm1, %ymm1, %ymm1   # acc for rows 2,3

    # Compute contributions from rows below
    # For k from block_start+2 to m-1, add A[k][i] * B[k][col] to row i
    leaq    (%rax,%rax,8), %r9    # A offset for row block (since m*8 bytes per row)
    # Actually A is m x m, so each row is m*8 bytes; but we need column access, so we'll do strided access

    # Better approach: iterate over k from block_start to m-1
    movq    %r11, %r8             # i = row index within block
    # For each source row k from i+1 to m-1 (since A[k][i] for k>i)
    # Wait, we need A[k][i] for k > i. For rows i, the only contributing k are > i.

    # Let's restructure: for each column index i (which is row index of B), 
    # we need sum_{k=i+1}^{m-1} A[k][i] * B[k][col]
    # B[i][col] = alpha * (B[i][col] + sum_{k>i} A[k][i]*B[k][col])

    # We'll iterate k from current row block end-1 down to block_start, 
    # accumulating into B[block_start.. block_start+3][col] using the A values.

    # Simpler: process each row i independently with scalar code for now,
    # to keep correctness clear. Then optimize if needed.

    # Actually, let's write a generic scalar version first (correct and clear), 
    # then we can vectorize later.

    # For performance, we can process 2 rows at a time by using two scalar accumulators
    # and computing the same k-loop.

    # We'll do this: for each block of 2 rows (i, i+1), 
    # accumulate from k = i+2 to m-1.

    # Process rows r11 and r11+1 in a loop
    movq    %r11, %r8
    # Initialize B[r11][col] and B[r11+1][col]
    movq    %r15, %rax
    imulq   $8, %r10, %rcx        # col*8
    addq    %rcx, %rax
    leaq    (%rax,%r8,8), %rdx    # &B[r11][col]

    # Load current B values (they'll be overwritten with new)
    vmovsd  (%rdx), %xmm0         # B[r11][col]
    vmovsd  8(%rdx), %xmm1        # B[r11+1][col]

    # Now loop over k from r11+2 to m-1
    leaq    2(%r8), %r9           # k start
    cmpq    %r12, %r9
    jge     .Lskip_inner1

.Linner1:
    # Compute A[k][r11] and A[k][r11+1]
    # A is row-major m x m: element (k,i) at k*m + i
    movq    %r9, %rax
    imulq   %r12, %rax            # k*m
    addq    %r11, %rax            # +i
    leaq    (%r14,%rax,8), %rcx   # &A[k][r11]
    vmovsd  (%rcx), %xmm2         # A[k][r11]
    vmovsd  8(%rcx), %xmm3        # A[k][r11+1]

    # Load B[k][col]
    movq    %r9, %rax
    imulq   %r13, %rax            # k*n (since B has n columns)
    addq    %r10, %rax            # +col
    leaq    (%r15,%rax,8), %rcx   # &B[k][col]
    vmovsd  (%rcx), %xmm4         # B[k][col]

    # acc0 += A[k][r11] * B[k][col]
    vmulsd  %xmm2, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    # acc1 += A[k][r11+1] * B[k][col]
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    incq    %r9
    cmpq    %r12, %r9
    jl      .Linner1

.Lskip_inner1:
    # Apply alpha and store back
    vmulsd  -8(%rbp), %xmm0, %xmm0
    vmulsd  -8(%rbp), %xmm1, %xmm1
    vmovsd  %xmm0, (%rdx)
    vmovsd  %xmm1, 8(%rdx)

    # Process rows r11+2 and r11+3
    movq    %r11, %r8
    addq    $2, %r8
    cmpq    %r12, %r8
    jge     .Ldone_block4

    leaq    (%rdx,16), %rdx       # &B[r11+2][col]
    vmovsd  (%rdx), %xmm0
    vmovsd  8(%rdx), %xmm1

    leaq    2(%r8), %r9
    cmpq    %r12, %r9
    jge     .Lskip_inner2

.Linner2:
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    leaq    (%r14,%rax,8), %rcx
    vmovsd  (%rcx), %xmm2
    vmovsd  8(%rcx), %xmm3

    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    leaq    (%r15,%rax,8), %rcx
    vmovsd  (%rcx), %xmm4

    vmulsd  %xmm2, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm1, %xmm1

    incq    %r9
    cmpq    %r12, %r9
    jl      .Linner2

.Lskip_inner2:
    vmulsd  -8(%rbp), %xmm0, %xmm0
    vmulsd  -8(%rbp), %xmm1, %xmm1
    vmovsd  %xmm0, (%rdx)
    vmovsd  %xmm1, 8(%rdx)

.Ldone_block4:
    addq    $4, %r11
    jmp     .Lrow_block

.Lless_than_4:
    # Handle remaining 1-3 rows with scalar code
    movq    %r11, %r8
    cmpq    %r12, %r8
    jge     .Lnext_col

    # Process row r8
    movq    %r15, %rax
    imulq   $8, %r10, %rcx
    addq    %rcx, %rax
    leaq    (%rax,%r8,8), %rdx   # &B[r8][col]
    vmovsd  (%rdx), %xmm0

    leaq    1(%r8), %r9
    cmpq    %r12, %r9
    jge     .Lskip_last_inner

.Llast_inner:
    movq    %r9, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    leaq    (%r14,%rax,8), %rcx
    vmovsd  (%rcx), %xmm2

    movq    %r9, %rax
    imulq   %r13, %rax
    addq    %r10, %rax
    leaq    (%r15,%rax,8), %rcx
    vmovsd  (%rcx), %xmm4

    vmulsd  %xmm2, %xmm4, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    incq    %r9
    cmpq    %r12, %r9
    jl      .Llast_inner

.Lskip_last_inner:
    vmulsd  -8(%rbp), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)

    # Next row
    incq    %r8
    cmpq    %r12, %r8
    jl      .Lless_than_4

.Lnext_col:
    incq    %r10
    jmp     .Lcol_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
