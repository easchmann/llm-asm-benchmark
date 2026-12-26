# bicg.s - BiCG kernel implementation for x86-64 with AVX2
# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)

.section .text
.global bicg
.type bicg, @function

bicg:
    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register mapping:
    # rdi = m (columns)
    # rsi = n (rows)
    # rdx = A (matrix, n x m, row-major)
    # rcx = s (output vector, size m)
    # r8  = q (output vector, size n)
    # r9  = p (input vector, size m)
    # [rbp+16] = r (input vector, size n)

    movq    %rdi, %r14        # r14 = m
    movq    %rsi, %r15        # r15 = n
    movq    %rdx, %r12        # r12 = A
    movq    %rcx, %r13        # r13 = s
    movq    %r8, %rbx         # rbx = q
    movq    %r9, %r10         # r10 = p
    movq    16(%rbp), %r11    # r11 = r

    # ------------------------------------------------------------
    # Zero s[0:m] and q[0:n] using AVX2 (4 doubles per iteration)
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0       # zero vector

    # Zero s
    testq   %r14, %r14
    jz      .L_zero_q
    movq    %r14, %rax
    shrq    $2, %rax                  # rax = m/4
    testq   %rax, %rax
    jz      .L_zero_s_rem
    movq    %r13, %rdi                # rdi = s
.L_zero_s_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .L_zero_s_vec
.L_zero_s_rem:
    movq    %r14, %rax
    andq    $3, %rax                  # rax = m%4
    jz      .L_zero_q
    movq    %r13, %rdi
    addq    %r14, %rax
    salq    $3, %rax                  # byte offset to end
    addq    %r13, %rax                # rax = &s[m]
    subq    $32, %rdi                 # point to last full vector? easier: scalar loop
    # Scalar remainder
    movq    %r14, %rcx
    andq    $~3, %rcx                 # rcx = m - m%4
    leaq    (%r13,%rcx,8), %rdi       # rdi = &s[aligned_part]
    xorl    %ecx, %ecx
.L_zero_s_scalar:
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r14, %rcx
    jne     .L_zero_s_scalar

    # Zero q
.L_zero_q:
    testq   %r15, %r15
    jz      .L_main_loop
    movq    %r15, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .L_zero_q_rem
    movq    %rbx, %rdi                # rdi = q
.L_zero_q_vec:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .L_zero_q_vec
.L_zero_q_rem:
    movq    %r15, %rax
    andq    $3, %rax
    jz      .L_main_loop
    movq    %rbx, %rdi
    movq    %r15, %rcx
    andq    $~3, %rcx
    leaq    (%rdi,%rcx,8), %rdi
.L_zero_q_scalar:
    vmovsd  %xmm0, (%rdi,%rcx,8)
    incq    %rcx
    cmpq    %r15, %rcx
    jne     .L_zero_q_scalar

    # ------------------------------------------------------------
    # Main computation loops
    # ------------------------------------------------------------
.L_main_loop:
    testq   %r15, %r15
    jz      .L_done

    # We will process rows (i) in outer loop, columns (j) in inner loop
    # Vectorize inner loop over j with step 4 (AVX2)

    xorq    %rax, %rax                # i = 0
.L_row_loop:
    # Load r[i] and broadcast
    vmovsd  (%r11,%rax,8), %xmm1
    vbroadcastsd %xmm1, %ymm1         # ymm1 = [r[i], r[i], r[i], r[i]]

    # Initialize q_i accumulator
    vxorpd  %ymm2, %ymm2, %ymm2       # ymm2 = q_i accumulator (4 doubles)

    # Inner loop over j
    xorq    %rcx, %rcx                # j = 0
    movq    %r14, %rdx                # m
    shrq    $2, %rdx                  # m/4
    testq   %rdx, %rdx
    jz      .L_inner_rem

    # Pointers for vector loop
    # A_row = A + i*m
    leaq    (%r12,%rax,8), %r8        # r8 = A + i*m (but m is not 8-byte stride)
    # Actually A[i*m + j] -> need i*m*8 + j*8
    # Better: compute base = A + i*m once per row
    imulq   %r14, %rax, %r9           # r9 = i*m (in elements)
    leaq    (%r12,%r9,8), %r8         # r8 = &A[i*m]  (row start)
    # p base
    movq    %r10, %r9                 # r9 = p
    # s base
    movq    %r13, %r11                # r11 = s

.L_inner_vec:
    # Load A[i*m + j : j+3] (4 doubles)
    vmovupd (%r8,%rcx,8), %ymm3       # ymm3 = A_ij

    # Load p[j:j+3]
    vmovupd (%r9,%rcx,8), %ymm4       # ymm4 = p_j

    # FMA: q_i += A_ij * p_j
    vfmadd231pd %ymm3, %ymm4, %ymm2   # ymm2 = ymm2 + ymm3 * ymm4

    # FMA: s[j:j+3] += r[i] * A_ij
    vfmadd231pd %ymm1, %ymm3, (%r11,%rcx,8)  # This is memory destination? No, vfmadd231pd doesn't support mem dest.
    # Need load s, fma, store
    vmovupd (%r11,%rcx,8), %ymm5
    vfmadd231pd %ymm1, %ymm3, %ymm5   # ymm5 = s + r[i]*A
    vmovupd %ymm5, (%r11,%rcx,8)

    addq    $4, %rcx
    decq    %rdx
    jnz     .L_inner_vec

    # Remainder loop for j (m%4)
.L_inner_rem:
    movq    %r14, %rdx
    andq    $3, %rdx
    jz      .L_store_qi

    # Scalar remainder
    # Recompute bases if needed (rcx = aligned_j)
    imulq   %r14, %rax, %r9           # r9 = i*m
    leaq    (%r12,%r9,8), %r8         # A_row
    addq    %rcx, %r8                 # A_row + j
    leaq    (%r10,%rcx,8), %r9        # p + j
    leaq    (%r13,%rcx,8), %r11       # s + j

.L_inner_scalar:
    vmovsd  (%r8), %xmm3              # A_ij
    vmovsd  (%r9), %xmm4              # p_j
    vfmadd231sd %xmm3, %xmm4, %xmm2   # q_i += A_ij * p_j  (low element of ymm2)
    vmovsd  (%r11), %xmm5             # s_j
    vfmadd231sd %xmm1, %xmm3, %xmm5   # s_j += r[i] * A_ij
    vmovsd  %xmm5, (%r11)             # store s_j
    addq    $8, %r8
    addq    $8, %r9
    addq    $8, %r11
    decq    %rdx
    jnz     .L_inner_scalar

    # Store q[i] (horizontal sum of ymm2)
.L_store_qi:
    # ymm2 holds 4 partial sums. Need horizontal add.
    vextractf128 $1, %ymm2, %xmm3     # high 128
    vaddpd  %xmm3, %xmm2, %xmm2       # add high to low
    vhaddpd %xmm2, %xmm2, %xmm2       # hadd
    vmovsd  %xmm2, (%rbx,%rax,8)      # q[i] = sum

    # Next row
    incq    %rax
    cmpq    %r15, %rax
    jne     .L_row_loop

.L_done:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size bicg, .-bicg
