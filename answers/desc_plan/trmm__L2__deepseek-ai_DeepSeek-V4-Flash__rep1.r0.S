    .text
    .globl trmm

# void trmm(long m, long n, double alpha, const double *A, double *B)
# System V AMD64: 
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # align stack

    movq    %rdi, %rbx              # rbx = m
    movq    %rsi, %r12              # r12 = n
    movq    %rdx, %r13              # r13 = A
    movq    %rcx, %r14              # r14 = B

    # --- scalar tail handling if n % 8 != 0 ---
    movq    %r12, %rax
    andq    $7, %rax                # tail = n % 8
    movq    %rax, %r15

    # vectorized main loop over columns j = 0,8,16,... (block of 8)
    xorq    %r8, %r8                # j = 0
.Lvector_loop:
    movq    %r12, %rax
    subq    %r8, %rax
    cmpq    $8, %rax
    jl      .Lvector_done

    # process columns j..j+7 (8 columns)
    # for i = m-1 down to 0
    leaq    -1(%rbx), %r9           # i = m-1
.Lrow_loop_vec:
    # compute base addresses for i, k = i+1
    # A element (k,i) : A + (k*m + i)*8
    # B element (i,j) : B + (i*n + j)*8

    # load B[i*n + j .. j+7] into ymm4 (current values) and ymm5 (accumulator)
    movq    %r14, %rax
    imulq   %r12, %r9               # i*n
    addq    %r8, %rax               # + j
    shlq    $3, %rax                # *8
    addq    %rax, %r14              # ptr to B[i][j]   (this modifies the base, but we'll restore)

    vmovupd (%r14), %ymm4           # current B values
    vmovapd %ymm4, %ymm5            # accumulator = diagonal * 1

    # inner loop k = i+1 .. m-1
    leaq    1(%r9), %r10            # k = i+1
    cmpq    %rbx, %r10
    jge     .Linner_done_vec

    # precompute stride for A and B per k increment
    # stride A = m*8 bytes
    # stride B = n*8 bytes
    imulq   $8, %rbx, %r11          # m*8
    imulq   $8, %r12, %rax          # n*8

.Linner_loop_vec:
    # A[k*m + i] : relative to A start, offset = (k*m + i)*8
    movq    %r10, %rcx              # k
    imulq   %rbx, %rcx              # k*m
    addq    %r9, %rcx               # + i
    shlq    $3, %rcx                # *8
    leaq    (%r13,%rcx), %rcx       # address of A[k*m + i]
    vbroadcastsd (%rcx), %ymm6      # broadcast a

    # load B[k*n + j .. j+7]
    movq    %r10, %rcx              # k
    imulq   %r12, %rcx              # k*n
    addq    %r8, %rcx               # + j
    shlq    $3, %rcx                # *8
    leaq    (%r14,%rcx), %rcx       # note: r14 still base B for row i
    vmovupd (%rcx), %ymm7

    vfmadd231pd %ymm7, %ymm6, %ymm5 # acc += a * B[k][j]

    incq    %r10
    cmpq    %rbx, %r10
    jl      .Linner_loop_vec

.Linner_done_vec:
    # multiply accumulator by alpha
    vbroadcastsd %xmm0, %ymm0
    vmulpd  %ymm0, %ymm5, %ymm5
    vmovupd %ymm5, (%r14)           # store back to B[i][j..j+7]

    # restore B base
    subq    %rax, %r14              # r14 back to original B

    decq    %r9
    jns     .Lrow_loop_vec

    # next vector block
    addq    $8, %r8
    jmp     .Lvector_loop

.Lvector_done:

    # --- scalar tail for remaining columns (1..7) ---
    cmpq    $0, %r15
    je      .Ldone

    # r15 = number of tail columns
    # base column index = j = n - r15
    movq    %r12, %r8
    subq    %r15, %r8               # j = n - tail

.Ltail_col_loop:
    # for i = m-1 down to 0
    leaq    -1(%rbx), %r9           # i = m-1
.Ltail_row_loop:
    # load B[i*n + j]
    movq    %r14, %rax
    imulq   %r12, %r9               # i*n
    addq    %r8, %rax               # + j
    shlq    $3, %rax
    leaq    (%r14,%rax), %rcx
    vmovsd  (%rcx), %xmm1           # acc = B[i][j]

    # inner loop k = i+1 .. m-1
    leaq    1(%r9), %r10            # k = i+1
    cmpq    %rbx, %r10
    jge     .Ltail_inner_done

.Ltail_inner_loop:
    # A[k*m + i]
    movq    %r10, %rax
    imulq   %rbx, %rax
    addq    %r9, %rax
    shlq    $3, %rax
    movsd   (%r13,%rax), %xmm2      # a = A[k][i]

    # B[k*n + j]
    movq    %r10, %rax
    imulq   %r12, %rax
    addq    %r8, %rax
    shlq    $3, %rax
    movsd   (%r14,%rax), %xmm3      # b = B[k][j]

    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1

    incq    %r10
    cmpq    %rbx, %r10
    jl      .Ltail_inner_loop

.Ltail_inner_done:
    vmulsd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%rcx)           # store to B[i][j]

    decq    %r9
    jns     .Ltail_row_loop

    incq    %r8                     # next column
    decq    %r15
    jnz     .Ltail_col_loop

.Ldone:
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
