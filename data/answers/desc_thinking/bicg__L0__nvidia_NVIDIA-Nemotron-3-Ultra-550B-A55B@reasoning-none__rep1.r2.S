# bicg.s - BiCG kernel implementation for x86-64 with AVX2
# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)

.section .text
.global bicg
.type bicg, @function

bicg:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register mapping (System V AMD64 ABI):
    # rdi = m (columns)
    # rsi = n (rows)
    # rdx = A (matrix, n x m, row-major)
    # rcx = s (output vector, size m)
    # r8  = q (output vector, size n)
    # r9  = p (input vector, size m)
    # [rbp+16] = r (input vector, size n)  (7th arg on stack)

    movq    %rdi, %r14        # r14 = m
    movq    %rsi, %r15        # r15 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = s
    movq    %r8,  %rbx        # rbx = q
    movq    %r9,  %r10        # r10 = p
    movq    16(%rbp), %r11    # r11 = r

    # ------------------------------------------------------------
    # Zero s[0:m] and q[0:n] using AVX2 (4 doubles per iteration)
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0       # zero vector

    # Zero s (size m in r14, pointer in r13)
    testq   %r14, %r14
    jz      .L_zero_q
    movq    %r14, %rax
    shrq    $2, %rax                  # rax = m/4 (vector iterations)
    testq   %rax, %rax
    jz      .L_zero_s_rem
    movq    %r13, %rdi                # rdi = s pointer
.L_zero_s_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .L_zero_s_vec

.L_zero_s_rem:
    movq    %r14, %rax
    andq    $3, %rax                  # rax = m%4 (scalar remainder)
    jz      .L_zero_q
    movq    %r14, %rcx
    andq    $~3, %rcx                 # rcx = m - m%4 (start of remainder)
    leaq    (%r13,%rcx,8), %rdi       # rdi = &s[aligned_part]
    xorl    %ecx, %ecx                # clear ecx for index
.L_zero_s_scalar:
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r14, %rcx
    jne     .L_zero_s_scalar

    # Zero q (size n in r15, pointer in rbx)
.L_zero_q:
    testq   %r15, %r15
    jz      .L_main_loop
    movq    %r15, %rax
    shrq    $2, %rax                  # rax = n/4
    testq   %rax, %rax
    jz      .L_zero_q_rem
    movq    %rbx, %rdi                # rdi = q pointer
.L_zero_q_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .L_zero_q_vec

.L_zero_q_rem:
    movq    %r15, %rax
    andq    $3, %rax                  # rax = n%4
    jz      .L_main_loop
    movq    %r15, %rcx
    andq    $~3, %rcx                 # rcx = n - n%4
    leaq    (%rbx,%rcx,8), %rdi       # rdi = &q[aligned_part]
.L_zero_q_scalar:
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r15, %rcx
    jne     .L_zero_q_scalar

    # ------------------------------------------------------------
    # Main computation loops
    # Outer loop over rows i (0..n-1), inner loop over columns j (0..m-1)
    # Vectorize inner loop over j with step 4 (AVX2, 256-bit = 4 doubles)
    # ------------------------------------------------------------
.L_main_loop:
    testq   %r15, %r15
    jz      .L_done

    xorq    %rax, %rax                # rax = i (row index)

.L_row_loop:
    # Load r[i] and broadcast to ymm1
    vmovsd  (%r11,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = [r[i], r[i], r[i], r[i]]

    # Initialize q_i accumulator (ymm2)
    vxorpd  %ymm2, %ymm2, %ymm2       # ymm2 = 0

    # Compute base address of A row i: A + i*m
    imulq   %r14, %rax, %r9           # r9 = i*m (element index)
    leaq    (%r12,%r9,8), %r8         # r8 = &A[i*m] (row start)

    # Inner loop over j, vectorized by 4
    xorq    %rcx, %rcx                # rcx = j (column index, in elements)
    movq    %r14, %rdx
    shrq    $2, %rdx                  # rdx = m/4 (vector iterations)
    testq   %rdx, %rdx
    jz      .L_inner_rem

.L_inner_vec:
    # Load A[i*m + j : j+3] (4 doubles)
    vmovupd (%r8,%rcx,8), %ymm3       # ymm3 = A_ij

    # Load p[j:j+3]
    vmovupd (%r10,%rcx,8), %ymm4      # ymm4 = p_j

    # FMA: q_i += A_ij * p_j   (ymm2 = ymm2 + ymm3 * ymm4)
    vfmadd231pd %ymm3, %ymm4, %ymm2

    # FMA: s[j:j+3] += r[i] * A_ij
    # Load s[j:j+3]
    vmovupd (%r13,%rcx,8), %ymm5
    # ymm5 = ymm5 + ymm1 * ymm3
    vfmadd231pd %ymm1, %ymm3, %ymm5
    # Store back to s
    vmovupd %ymm5, (%r13,%rcx,8)

    addq    $4, %rcx                  # j += 4
    decq    %rdx
    jnz     .L_inner_vec

    # Remainder loop for j (m%4), scalar
.L_inner_rem:
    movq    %r14, %rdx
    andq    $3, %rdx                  # rdx = m%4
    jz      .L_store_qi

    # Use temp registers for remainder pointers to preserve r8, r9, r11
    leaq    (%r8,%rcx,8), %rsi        # rsi = &A[i*m + j]
    leaq    (%r10,%rcx,8), %rdi       # rdi = &p[j]
    leaq    (%r13,%rcx,8), %rbp       # rbp = &s[j]

.L_inner_scalar:
    # Load A_ij, p_j
    vmovsd  (%rsi), %xmm3
    vmovsd  (%rdi), %xmm4
    # q_i += A_ij * p_j  (accumulate in low element of ymm2)
    vfmadd231sd %xmm3, %xmm4, %xmm2
    # Load s_j
    vmovsd  (%rbp), %xmm5
    # s_j += r[i] * A_ij
    vfmadd231sd %xmm1, %xmm3, %xmm5
    # Store s_j
    vmovsd  %xmm5, (%rbp)

    addq    $8, %rsi
    addq    $8, %rdi
    addq    $8, %rbp
    decq    %rdx
    jnz     .L_inner_scalar

    # Horizontal sum of ymm2 to get q[i]
.L_store_qi:
    # ymm2 has 4 partial sums. Reduce to scalar.
    vextractf128 $1, %ymm2, %xmm3     # xmm3 = high 128 bits
    vaddpd  %xmm3, %xmm2, %xmm2       # xmm2 = low + high
    vhaddpd %xmm2, %xmm2, %xmm2       # horizontal add within xmm2
    vmovsd  %xmm2, (%rbx,%rax,8)      # q[i] = sum

    # Next row
    incq    %rax
    cmpq    %r15, %rax
    jne     .L_row_loop

.L_done:
    # Clean up AVX state
    vzeroupper

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
