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
    vmovapd %xmm0, %xmm1        # xmm1 = alpha (scalar, will be broadcast as needed)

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
    vmulpd  %xmm1, %ymm0, %ymm0

    # If k loop is non-empty, perform accumulation
    testq   %r8, %r8
    jle     .Ltrmm_vec_store

    # Set up pointers for k loop
    # ptrA starts at rsi (=&A[i+1][i])
    # ptrB_k starts at &B[i+1][chunk_start]
    # &B[i+1][0] = B + (i+1) * n * 8
    leaq    1(%rax), %r11       # r11 = i + 1 (temp, we don't need chunk count here anymore)
    imulq   %r9, %r11, %r11     # r11 = (i+1) * (n*8)
    leaq    (%r15, %r11), %r11  # r11 = &B[i+1][0]
    leaq    (%r11, %rdx), %r11  # r11 = &B[i+1][chunk_start]

    movq    %r8, %r10           # r10 = k_count (copy, since we'll decrement)

.Ltrmm_k_loop:
    # Load A[k][i] and broadcast
    vmovsd  (%rsi), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # Load B[k][chunk], multiply by A[k][i], add to accumulator
    vmovapd (%r11), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    # Advance pointers
    addq    %r10, %rsi          # ptrA += m*8? No! r10 is k_count.
    # Wait, I need the stride for A. That's in the original r10 which I clobbered.
    # Let me fix register allocation.
    
    # Let's restart the register usage carefully.
    # r10 was m*8. I used it for k_count.
    # I need m*8 stride.
    # Let's keep m*8 in a different register or recalculate.
    # Actually, I can just use the stride from the pre-computed value if I don't clobber it.
    # In the prologue: imulq $8, %r12, %r10. So r10 is m*8.
    # In the k loop, I used r10 for k_count. That's a conflict.
    # Let's use a different register for k_count.
    # We have r8 available (it held k_count, but I copied it to r10).
    # Let's use r8 directly as the counter and decrement it.
    # And keep m*8 in r10.

    # Let's redo the k loop setup and body.

.Ltrmm_scalar_start:
    # This label is a placeholder for now, need to implement scalar part.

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
