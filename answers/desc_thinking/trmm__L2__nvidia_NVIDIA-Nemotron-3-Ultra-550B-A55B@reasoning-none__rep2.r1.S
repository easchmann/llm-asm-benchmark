.section .text
.align 16
.globl trmm
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # System V AMD64 ABI:
    #   rdi = m
    #   rsi = n
    #   xmm0 = alpha
    #   rcx = A
    #   r8  = B

    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp        # m
    movq    %rsi, %r15        # n
    movq    %rcx, %r12        # A
    movq    %r8,  %r13        # B
    vmovsd  %xmm0, %xmm7      # alpha (keep in xmm7)

    # Pointers to current rows
    movq    %r13, %r14        # B_ptr = B (row 0)
    movq    %r12, %rbx        # A_ptr = A (row 0)

    # Initialize all rows of B: B[i][j] *= alpha
    xorq    %rdi, %rdi        # i = 0
.L_init_rows:
    cmpq    %rbp, %rdi
    jge     .L_main_loop

    movq    %r14, %rsi        # dst = B_ptr
    movq    %r15, %rcx        # n
    vbroadcastsd %xmm7, %ymm0 # ymm0 = [alpha, alpha, alpha, alpha]
    testq   %rcx, %rcx
    jz      .L_init_next_row

    # Vectorized initialization (4 doubles per iteration)
    xorq    %rax, %rax
.L_init_vec:
    cmpq    %rcx, %rax
    jae     .L_init_scalar
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .L_init_vec

.L_init_scalar:
    # Handle remaining elements (n % 4)
    leaq    (%rsi,%rax,8), %rsi
    subq    %rax, %rcx
    jz      .L_init_next_row
.L_init_scalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_init_scalar_loop

.L_init_next_row:
    imulq   %rbp, %rdi        # rdi = i * m (byte offset will be *8)
    leaq    (%r13,%rdi,8), %r14 # B_ptr = B + i*m
    movq    %rbp, %rdi        # restore m to rdi? No, rdi is loop counter i.
    # We need i back. Let's use a different register for loop counter.
    # Actually, simpler: keep i in rdi, compute offset each time.
    # r14 = B + i*m*8. Next row: r14 += m*8.
    addq    %rbp, %r14        # B_ptr += m (elements) -> bytes += m*8. Wait.
    # r14 holds address. m is in rbp (elements). Stride in bytes is m*8.
    # So addq $m*8, %r14. But m is variable.
    # Better: leaq (%r14, %rbp, 8), %r14
    leaq    (%r14, %rbp, 8), %r14
    incq    %rdi
    jmp     .L_init_rows

.L_main_loop:
    # Main computation: for k = 0 to m-1
    xorq    %rdi, %rdi        # k = 0
.L_k_loop:
    cmpq    %rbp, %rdi
    jge     .L_done

    # Load B[k] row (source row)
    # B is m x n, row-major. Row k starts at B + k * m * 8.
    movq    %rbp, %rax
    imulq   %rdi, %rax        # rax = k * m
    leaq    (%r13,%rax,8), %rsi   # rsi = &B[k][0]

    # Process column k of A (which is row k of A^T) to update rows j > k
    # A is lower triangular, row-major. A[j][k] for j > k is at A[j*m + k].
    # For fixed k, we iterate j = k+1 .. m-1.
    # A_ptr for column k, row j=k+1: A + (k+1)*m + k
    movq    %rdi, %rax
    incq    %rax              # j = k+1
    imulq   %rbp, %rax        # j * m
    addq    %rdi, %rax        # + k
    leaq    (%r12,%rax,8), %rdx   # rdx = &A[j][k] for j=k+1

    # Loop over j = k+1 to m-1
    movq    %rdi, %rcx
    incq    %rcx              # j = k+1
.L_j_loop:
    cmpq    %rbp, %rcx
    jge     .L_next_k

    # Load A[j][k] (scalar)
    vmovsd  (%rdx), %xmm1     # xmm1 = A[j][k]
    vbroadcastsd %xmm1, %ymm1 # ymm1 = [A[j][k], A[j][k], A[j][k], A[j][k]]

    # Destination row B[j]
    movq    %rbp, %rax
    imulq   %rcx, %rax        # j * m
    leaq    (%r13,%rax,8), %rdi   # rdi = &B[j][0]

    # Vectorized update: B[j] += A[j][k] * B[k] (4 doubles at a time)
    movq    %r15, %rax        # n
    xorq    %r8, %r8          # col = 0
.L_vec_update:
    cmpq    %rax, %r8
    jae     .L_scalar_update
    vmovupd (%rsi,%r8,8), %ymm2   # load 4 elements of B[k]
    vmulpd  %ymm1, %ymm2, %ymm2   # A[j][k] * B[k]
    vmovupd (%rdi,%r8,8), %ymm3   # load 4 elements of B[j]
    vaddpd  %ymm2, %ymm3, %ymm3   # B[j] += ...
    vmovupd %ymm3, (%rdi,%r8,8)   # store
    addq    $4, %r8
    jmp     .L_vec_update

.L_scalar_update:
    # Remaining columns
    subq    %r8, %rax         # rax = n - col
    jz      .L_next_j
    leaq    (%rsi,%r8,8), %rsi
    leaq    (%rdi,%r8,8), %rdi
.L_scalar_loop:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%rdi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jnz     .L_scalar_loop

.L_next_j:
    # Next A[j][k]: move to next row (m elements) -> address += m*8
    leaq    (%rdx, %rbp, 8), %rdx
    incq    %rcx
    jmp     .L_j_loop

.L_next_k:
    incq    %rdi
    jmp     .L_k_loop

.L_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
