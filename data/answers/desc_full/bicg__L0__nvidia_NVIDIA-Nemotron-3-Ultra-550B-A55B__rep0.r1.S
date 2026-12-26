.section .text
.globl bicg
.type bicg, @function
.cfi_startproc
bicg:
    # Load 7th argument (r) before pushing callee-saved registers
    mov 8(%rsp), %r10           # r10 = r

    # Save callee-saved registers
    push %r12
    .cfi_def_cfa_offset 16
    .cfi_offset %r12, -16
    push %r13
    .cfi_def_cfa_offset 24
    .cfi_offset %r13, -24
    push %r14
    .cfi_def_cfa_offset 32
    .cfi_offset %r14, -32

    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
    # Compute m*8 for row stride
    lea (,%rdi,8), %r12         # r12 = m8 = m * 8
    # Compute m_vec = largest multiple of 4 <= m
    mov %rdi, %r14
    and $-4, %r14               # r14 = m_vec
    mov %rdx, %r13              # r13 = row_ptr = A (current row pointer)

    # Zero s[0..m-1] using vector stores
    vxorpd %ymm0, %ymm0, %ymm0  # ymm0 = 0
    xor %rax, %rax              # rax = j = 0
.Lzero_vec:
    cmp %rax, %r14
    jge .Lzero_scalar
    vmovupd %ymm0, (%rcx,%rax,8)
    add $4, %rax
    jmp .Lzero_vec
.Lzero_scalar:
    cmp %rax, %rdi
    jge .Lzero_done
    vmovsd %xmm0, (%rcx,%rax,8)
    inc %rax
    jmp .Lzero_scalar
.Lzero_done:

    # Outer loop over i = 0..n-1
    xor %r11, %r11              # r11 = i = 0
.Louter:
    cmp %r11, %rsi
    jge .Louter_done

    # Load r[i] and broadcast
    vmovsd (%r10,%r11,8), %xmm1
    vmovapd %xmm1, %xmm8        # xmm8 = scalar r[i] (preserved for remainder)
    vbroadcastsd %xmm1, %ymm1   # ymm1 = [r[i], r[i], r[i], r[i]]

    # Accumulators for q[i]
    vxorpd %ymm5, %ymm5, %ymm5  # ymm5 = vector accumulator
    vxorpd %xmm7, %xmm7, %xmm7  # xmm7 = scalar accumulator

    # Inner loop over j = 0..m-1
    xor %rax, %rax              # rax = j = 0
.Linner_vec:
    cmp %rax, %r14
    jge .Linner_scalar

    # Load A[i][j..j+3] and p[j..j+3]
    vmovupd (%r13,%rax,8), %ymm2
    vmovupd (%r9,%rax,8), %ymm3

    # q[i] += A * p (vector)
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5

    # s[j..j+3] += r[i] * A[i][j..j+3]
    vmulpd %ymm2, %ymm1, %ymm6
    vmovupd (%rcx,%rax,8), %ymm4
    vaddpd %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)

    add $4, %rax
    jmp .Linner_vec

.Linner_scalar:
    cmp %rax, %rdi
    jge .Linner_done

    # Scalar remainder for one element
    movsd (%r13,%rax,8), %xmm2      # Aij
    movsd (%r9,%rax,8), %xmm3       # pj
    mulsd %xmm2, %xmm3              # Aij * pj
    addsd %xmm3, %xmm7              # q_acc += Aij*pj

    movsd (%rcx,%rax,8), %xmm4      # s[j]
    movapd %xmm8, %xmm9             # xmm9 = r[i]
    mulsd %xmm2, %xmm9              # r[i] * Aij
    addsd %xmm9, %xmm4              # s[j] += r[i]*Aij
    movsd %xmm4, (%rcx,%rax,8)      # store s[j]

    inc %rax
    jmp .Linner_scalar

.Linner_done:
    # Horizontal sum of ymm5 (4 doubles) -> xmm5
    vextractf128 $1, %ymm5, %xmm6
    vaddpd %xmm6, %xmm5, %xmm5
    vhaddpd %xmm5, %xmm5, %xmm5     # xmm5[0] = sum of 4 elements

    # Add scalar remainder
    addsd %xmm7, %xmm5

    # Store q[i]
    vmovsd %xmm5, (%r8,%r11,8)

    # Advance to next row
    add %r12, %r13                  # row_ptr += m8
    inc %r11
    jmp .Louter

.Louter_done:
    vzeroupper

    # Restore callee-saved registers
    pop %r14
    .cfi_def_cfa_offset 24
    pop %r13
    .cfi_def_cfa_offset 16
    pop %r12
    .cfi_def_cfa_offset 8
    ret
.cfi_endproc
.size bicg, .-bicg
