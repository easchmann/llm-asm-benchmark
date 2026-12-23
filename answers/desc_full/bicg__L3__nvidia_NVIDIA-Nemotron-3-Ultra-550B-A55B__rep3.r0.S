.section .text
.globl bicg
.type bicg, @function
bicg:
    .cfi_startproc
    # Save callee-saved registers
    pushq   %r12
    .cfi_def_cfa_offset 16
    .cfi_offset %r12, -16
    pushq   %r13
    .cfi_def_cfa_offset 24
    .cfi_offset %r13, -24

    # Arguments:
    # rdi = m (long)
    # rsi = n (long)
    # rdx = A (const double*)
    # rcx = s (double*)
    # r8  = q (double*)
    # r9  = p (const double*)
    # [rsp+24] = r (const double*)  (7th argument, after two pushes)
    movq    24(%rsp), %r10        # r10 = r

    # ------------------------------------------------------------
    # Zero the output vector s (size m)
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0   # ymm0 = 0
    xorq    %rax, %rax            # index j = 0
    movq    %rdi, %r11            # r11 = m
    shrq    $2, %r11              # r11 = m/4
    jz      .zero_remainder
.zero_loop:
    vmovupd %ymm0, (%rcx,%rax,8)  # store 4 zeros to s
    addq    $4, %rax
    decq    %r11
    jnz     .zero_loop
.zero_remainder:
    movq    %rdi, %r11
    andq    $3, %r11              # r11 = m % 4
    jz      .after_zero
    leaq    (%rcx,%rax,8), %r13   # r13 = &s[j]
.zero_scalar:
    movq    $0, (%r13)
    addq    $8, %r13
    decq    %r11
    jnz     .zero_scalar
.after_zero:

    # ------------------------------------------------------------
    # Outer loop over rows i = 0 .. n-1
    # ------------------------------------------------------------
    xorq    %r11, %r11            # i = 0
.outer_loop:
    # row_base = A + i * m * 8
    movq    %r11, %r12
    imulq   %rdi, %r12            # r12 = i * m
    leaq    (%rdx,%r12,8), %r12   # r12 = &A[i*m]

    # Broadcast r[i] to ymm4
    vbroadcastsd (%r10,%r11,8), %ymm4

    # q_i accumulator (scalar double in xmm12)
    vxorpd  %xmm12, %xmm12, %xmm12

    # ------------------------------------------------------------
    # Inner loop over columns j = 0 .. m-1, step 4
    # ------------------------------------------------------------
    xorq    %rax, %rax            # j = 0
    movq    %rdi, %r13
    shrq    $2, %r13              # r13 = m/4
    jz      .inner_remainder
.inner_loop:
    # Load 4 elements of A row: ymm0 = A[i*m + j .. j+3]
    vmovupd (%r12,%rax,8), %ymm0
    # Load 4 elements of p: ymm1 = p[j .. j+3]
    vmovupd (%r9,%rax,8), %ymm1

    # Multiply for q_i dot product: ymm2 = ymm0 * ymm1
    vmulpd  %ymm1, %ymm0, %ymm2
    # Horizontal sum of 4 doubles in ymm2
    vhaddpd %ymm2, %ymm2, %ymm2           # ymm2 = [a0+a1, a0+a1, a2+a3, a2+a3]
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm3 # ymm3 = [a2+a3, a2+a3, a0+a1, a0+a1]
    vaddpd  %ymm3, %ymm2, %ymm2           # ymm2 = [sum4, sum4, sum4, sum4]
    vmovq   %xmm2, %xmm3                  # extract low 64 bits (sum4)
    addsd   %xmm3, %xmm12                 # accumulate into q_i

    # Update s: s[j..j+3] += A[i*m + j..j+3] * r[i]
    vmovupd (%rcx,%rax,8), %ymm3          # load s[j..j+3]
    vfmadd231pd %ymm0, %ymm4, %ymm3       # ymm3 = ymm0 * ymm4 + ymm3
    vmovupd %ymm3, (%rcx,%rax,8)          # store back to s

    addq    $4, %rax
    decq    %r13
    jnz     .inner_loop

.inner_remainder:
    # Handle remaining 1, 2, or 3 elements (m % 4)
    movq    %rdi, %r13
    andq    $3, %r13
    jz      .store_q
.scalar_loop:
    # q_i += A[i*m + j] * p[j]
    movsd   (%r12,%rax,8), %xmm0
    mulsd   (%r9,%rax,8), %xmm0
    addsd   %xmm0, %xmm12

    # s[j] += A[i*m + j] * r[i]
    movsd   (%rcx,%rax,8), %xmm1
    movsd   (%r12,%rax,8), %xmm0
    mulsd   (%r10,%r11,8), %xmm0
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rcx,%rax,8)

    addq    $1, %rax
    decq    %r13
    jnz     .scalar_loop

.store_q:
    # Store q[i] = q_i
    movsd   %xmm12, (%r8,%r11,8)

    incq    %r11
    cmpq    %rsi, %r11
    jl      .outer_loop

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    popq    %r13
    .cfi_def_cfa_offset 16
    popq    %r12
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size bicg, .-bicg
