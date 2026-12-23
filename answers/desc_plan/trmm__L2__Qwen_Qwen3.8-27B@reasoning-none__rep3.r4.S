/* trmm(long m, long n, double alpha, const double *A, double *B) */
/* Computes B = alpha * A^T * B in-place */
/* A is m x m unit lower triangular (row-major). B is m x n (row-major). */
/* System V x86-64 calling convention */

    .text
    .globl trmm
    .type trmm, @function

trmm:
    # Arguments:
    # %rdi: m
    # %rsi: n
    # %xmm0: alpha
    # %rcx: A
    # %r8: B

    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r9
    pushq   %r10
    pushq   %r11

    # Save arguments to callee-saved/available registers
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rcx, %r14          # r14 = A
    movq    %r8,  %r15          # r15 = B
    movsd   %xmm0, %xmm1        # xmm1 = alpha

    # Early exit if m <= 0 or n <= 0
    testq   %r12, %r12
    jle     .Ltrmm_done
    testq   %r13, %r13
    jle     .Ltrmm_done

    # Pre-compute strides in bytes
    imulq   $8, %r12, %r10      # r10 = m * 8 (stride for A column)
    imulq   $8, %r13, %r9       # r9  = n * 8 (stride for B row)

    # Outer loop: i = 0 to m-1
    xorl    %eax, %eax          # i = 0

.Ltrmm_outer:
    # %rax = i

    # Compute pointer to B[i][0]
    imulq   %r9, %rax, %rbx     # rbx = i * (n * 8)
    leaq    (%r15, %rbx), %rbx  # rbx = &B[i][0]

    # Compute pointer to A[i+1][i] (first element of column i below diagonal)
    # Address = A + (i+1) * m * 8 + i * 8
    leaq    1(%rax), %rcx       # rcx = i + 1
    imulq   %r10, %rcx, %rcx    # rcx = (i+1) * (m*8)
    leaq    (%r14, %rcx), %rcx  # rcx = A + (i+1)*m*8
    leaq    (%rcx, %rax, 8), %rsi # rsi = &A[i+1][i]

    # k loop count = m - 1 - i
    movq    %r12, %r8
    subq    %rax, %r8           # r8 = m - i
    decq    %r8                 # r8 = m - i - 1

    # Compute n / 8 and n % 8
    movq    %r13, %rcx
    movq    %rcx, %r11
    sarq    $3, %r11            # r11 = n / 8 (vector chunk count)
    andq    $7, %rcx            # rcx = n % 8 (scalar remainder count)

    # --- Vectorized part: process 8 columns at a time ---
    xorl    %edi, %edi          # edi = chunk index (0 to r11-1)
    testq   %r11, %r11
    jle     .Ltrmm_scalar_start

.Ltrmm_vec_loop:
    # Chunk starts at column j = edi * 8
    # Byte offset = edi * 64
    imulq   $64, %rdi, %rdx     # rdx = edi * 64

    # Pointer to B[i][chunk_start]
    leaq    (%rbx, %rdx), %rdx  # rdx = &B[i][j]

    # Initialize accumulator: acc = alpha * B[i][chunk]
    vmovapd (%rdx), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0

    # If k loop is non-empty, perform accumulation
    testq   %r8, %r8
    jle     .Ltrmm_vec_store

    # Set up pointers for k loop
    # ptrA starts at rsi (=&A[i+1][i])
    # ptrB_k starts at &B[i+1][chunk_start]
    # &B[i+1][0] = B + (i+1) * n * 8
    leaq    1(%rax), %r11       # r11 = i + 1
    imulq   %r9, %r11, %r11     # r11 = (i+1) * (n*8)
    leaq    (%r15, %r11), %r11  # r11 = &B[i+1][0]
    leaq    (%r11, %rdx), %r11  # r11 = &B[i+1][chunk_start]

    movq    %r8, %r10           # r10 = k_count (copy)

.Ltrmm_k_loop:
    # Load A[k][i] and broadcast
    vmovsd  (%rsi), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Load B[k][chunk], multiply by A[k][i], add to accumulator
    vmovapd (%r11), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # Advance pointers
    addq    %r10, %rsi          # ptrA += m*8
    addq    %r9, %r11           # ptrB_k += n*8

    decq    %r10
    jne     .Ltrmm_k_loop

.Ltrmm_vec_store:
    # Store accumulator to B[i][chunk]
    vmovapd %ymm0, (%rdx)

    # Next chunk
    addq    $8, %rdi
    cmpq    %r11, %rdi
    jl      .Ltrmm_vec_loop

    # --- Scalar remainder part ---
    # Scalar part starts at column index = (n / 8) * 8
    movq    %r13, %rdx
    subq    %rcx, %rdx          # rdx = scalar_start column index

    # If no remainder, skip scalar loop
    testq   %rcx, %rcx
    jle     .Ltrmm_next_outer

.Ltrmm_scalar_start:
    # rdx = starting column index for scalar part
    # rcx = number of scalar columns remaining

    # Re-establish ptrA for column i
    leaq    1(%rax), %r11       # r11 = i + 1
    imulq   %r10, %r11, %r11    # r11 = (i+1) * (m*8)
    leaq    (%r14, %r11), %r11  # r11 = A + (i+1)*m*8
    leaq    (%r11, %rax, 8), %rsi # rsi = &A[i+1][i]

.Ltrmm_scalar_loop:
    # rdx = current column index j
    # rcx = remaining scalar columns
    # r8 = k_count (m-1-i)
    # rsi = &A[i+1][i]
    # rbx = &B[i][0]

    # Compute address of B[i][j]
    leaq    (%rbx, %rdx, 8), %r11  # r11 = &B[i][j]

    # Load B[i][j] and multiply by alpha
    movsd   (%r11), %xmm4
    mulsd   %xmm1, %xmm4

    # If k loop is non-empty, perform accumulation
    testq   %r8, %r8
    jle     .Ltrmm_scalar_store

    # Set up ptrB_k = &B[i+1][j] = r11 + n*8
    movq    %r11, %rdx          # Save &B[i][j] in rdx temporarily? No, let's use r10
    addq    %r9, %r11           # r11 = &B[i+1][j]

    movq    %r8, %r10           # r10 = k_count

.Ltrmm_scalar_k_loop:
    movsd   (%rsi), %xmm2       # A[k][i]
    movsd   (%r11), %xmm3       # B[k][j]
    mulsd   %xmm2, %xmm3
    addsd   %xmm3, %xmm4

    addq    %r10, %rsi
    addq    %r9, %r11

    decq    %r10
    jne     .Ltrmm_scalar_k_loop

.Ltrmm_scalar_store:
    # Store to B[i][j]. We need to recompute the address since r11 was modified.
    # Actually, we saved it? No. Let's recompute.
    leaq    (%rbx, %rdx, 8), %r11
    movsd   %xmm4, (%r11)

    # Next scalar column
    addq    $1, %rdx
    decq    %rcx
    jne     .Ltrmm_scalar_loop

.Ltrmm_next_outer:
    addq    $1, %rax
    cmpq    %r12, %rax
    jl      .Ltrmm_outer

.Ltrmm_done:
    vzeroupper
    popq    %r11
    popq    %r10
    popq    %r9
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
