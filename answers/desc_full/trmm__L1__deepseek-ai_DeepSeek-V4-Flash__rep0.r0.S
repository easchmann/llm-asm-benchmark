    .text
    .globl trmm
    .type trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m
# rsi = n
# xmm0 = alpha
# rdx = A
# rcx = B

trmm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha in xmm register (we'll keep it in xmm15)
    vmovsd  %xmm0, %xmm15

    movq    %rdi, %r8          # r8 = m
    movq    %rsi, %r9          # r9 = n
    movq    %rdx, %r10         # r10 = A
    movq    %rcx, %r11         # r11 = B

    # We'll iterate over rows i from m-1 down to 0.
    # This allows accumulate in-place with only one pass.
    leaq    -1(%r8), %rax      # i = m-1
    movq    %rax, %r12         # r12 = i

.Lrow_loop:
    testq   %r12, %r12
    jl      .Ldone

    # Compute B[i][j] for all j
    # Let's loop over j in groups of 4 (double) using AVX2
    movq    %r12, %rbx         # i
    imulq   %r9, %rbx          # offset = i*n
    leaq    (%r11,%rbx,8), %r13    # ptr = B + i*n  (pointer to row i)

    # Initialize sum terms to zero for each 4 doubles
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovapd %ymm0, %ymm1
    vmovapd %ymm0, %ymm2
    vmovapd %ymm0, %ymm3

    # j loop with 4-wide unroll
    xorq    %rsi, %rsi         # j = 0
    movq    %r9, %rcx
    shrq    $2, %rcx           # number of 4-wide blocks
    testq   %rcx, %rcx
    je      .Ltail4

    # For each j_block:
    # prod = sum_{k=i+1}^{m-1} A[k][i] * B[k][j]
    # We integrate k-loop inside j-block to improve cache usage.
    # But for clarity and correctness, we'll simple loop over k.
    # Since there are no assumptions about small values, we just do it straightforward.
    
    # Actually for efficiency, we can compute B[i][j] by summing over k.
    # Let's implement j-loop first, then inside it do k-loop for each 4 j's.
    # But to use AVX, we'll process 4 columns at a time.

.Lj_loop4:
    # for k from i+1 to m-1
    leaq    1(%r12), %r14      # k = i+1
    cmpq    %r8, %r14
    jge     .Lno_k4

    vxorpd  %ymm4, %ymm4, %ymm4    # accumulator for this j-block

.Lk_loop4:
    # compute index: A[k][i] = A[k*m + i]
    movq    %r14, %rax
    imulq   %r8, %rax           # k * m
    addq    %r12, %rax          # + i
    leaq    (%r10,%rax,8), %r15 # ptr to A[k][i]
    vbroadcastsd (%r15), %ymm5  # load scalar A[k][i] into all 4 lanes

    # B[k][j..j+3]
    movq    %r14, %rax
    imulq   %r9, %rax           # k * n
    addq    %rsi, %rax          # + j
    leaq    (%r11,%rax,8), %r15 # ptr to B[k][j]
    vmovupd (%r15), %ymm6       # load 4 doubles

    vfmadd231pd %ymm5, %ymm6, %ymm4
    incq    %r14
    cmpq    %r8, %r14
    jl      .Lk_loop4

    # After k-loop, add sum to B[i][j]
    vmovupd (%r13,%rsi,8), %ymm7   # B[i][j..j+3]
    vaddpd  %ymm4, %ymm7, %ymm7
    vmulpd  %ymm15, %ymm7, %ymm7
    vmovupd %ymm7, (%r13,%rsi,8)

.Lno_k4:
    addq    $4, %rsi
    decq    %rcx
    jne     .Lj_loop4

.Ltail4:
    # Handle leftover j's (0 to 3)
    movq    %r9, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    je      .Lnext_row

.Lj_loop_tail:
    # scalar loop
    vxorpd  %xmm0, %xmm0, %xmm0
    leaq    1(%r12), %r14       # k = i+1
    cmpq    %r8, %r14
    jge     .Lno_k_tail

.Lk_loop_tail:
    movq    %r14, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    leaq    (%r10,%rax,8), %r15
    vmovsd  (%r15), %xmm1       # A[k][i]

    movq    %r14, %rax
    imulq   %r9, %rax
    addq    %rsi, %rax
    leaq    (%r11,%rax,8), %r15
    vmovsd  (%r15), %xmm2       # B[k][j]
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    incq    %r14
    cmpq    %r8, %r14
    jl      .Lk_loop_tail

.Lno_k_tail:
    vmovsd  (%r13,%rsi,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vmovsd  %xmm1, (%r13,%rsi,8)

    incq    %rsi
    decq    %rcx
    jne     .Lj_loop_tail

.Lnext_row:
    decq    %r12
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size trmm, .-trmm
