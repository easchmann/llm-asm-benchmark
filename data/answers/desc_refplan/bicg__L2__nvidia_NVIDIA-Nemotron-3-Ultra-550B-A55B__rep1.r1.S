.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack
    mov 8(%rsp), %r10

    # Zero output vector s (length m)
    # %rdi = m, %rcx = s
    xor %rax, %rax
    vxorpd %ymm0, %ymm0, %ymm0
    mov %rdi, %r11
    and $-4, %r11                 # %r11 = m & -4 (vector loop limit)

    test %r11, %r11
    jz .L_scalar_zero_s
.L_vec_zero_s:
    vmovupd %ymm0, (%rcx, %rax, 8)
    add $4, %rax
    cmp %r11, %rax
    jl .L_vec_zero_s

.L_scalar_zero_s:
    cmp %rdi, %rax
    jge .L_s_zero_done
.L_scalar_zero_loop:
    vmovsd %xmm0, (%rcx, %rax, 8)
    inc %rax
    cmp %rdi, %rax
    jl .L_scalar_zero_loop
.L_s_zero_done:

    # Outer loop over rows (n iterations)
    # %rsi = n (row counter)
    # %rdx = A (current row pointer)
    # %r10 = r (current element pointer)
    # %r8  = q (current element pointer)
    test %rsi, %rsi
    jz .L_done

.L_outer_loop:
    # Broadcast r[i] to ymm3 for vector part
    vbroadcastsd (%r10), %ymm3

    # Accumulators for q[i]: ymm2 (vector), xmm1 (scalar)
    vxorpd %ymm2, %ymm2, %ymm2
    vxorpd %xmm1, %xmm1, %xmm1

    # Vectorized inner loop over columns (step 4)
    xor %rax, %rax
    test %r11, %r11
    jz .L_scalar_inner

.L_vec_inner:
    # Load A[i, j..j+3]
    vmovupd (%rdx, %rax, 8), %ymm4
    # Load p[j..j+3]
    vmovupd (%r9, %rax, 8), %ymm5
    # ymm2 += A * p
    vfmadd231pd %ymm4, %ymm5, %ymm2

    # Load s[j..j+3], update s += A * r[i], store
    vmovupd (%rcx, %rax, 8), %ymm5
    vfmadd231pd %ymm4, %ymm3, %ymm5
    vmovupd %ymm5, (%rcx, %rax, 8)

    add $4, %rax
    cmp %r11, %rax
    jl .L_vec_inner

    # Scalar cleanup for remaining columns
    # Load r[i] once for scalar part
    vmovsd (%r10), %xmm3

.L_scalar_inner:
    cmp %rdi, %rax
    jge .L_inner_done

.L_scalar_loop:
    # Load A[i, j] and p[j]
    vmovsd (%rdx, %rax, 8), %xmm4
    vmovsd (%r9, %rax, 8), %xmm5
    # Scalar accumulator for q[i]
    vmulsd %xmm4, %xmm5, %xmm5
    vaddsd %xmm5, %xmm1, %xmm1

    # Update s[j] += A[i, j] * r[i]
    vmulsd %xmm4, %xmm3, %xmm5
    vmovsd (%rcx, %rax, 8), %xmm4
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx, %rax, 8)

    inc %rax
    cmp %rdi, %rax
    jl .L_scalar_loop

.L_inner_done:
    # Reduce ymm2 (4 partial sums) to scalar and add to xmm1
    vextractf128 $1, %ymm2, %xmm3
    vaddpd %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1

    # Store q[i]
    vmovsd %xmm1, (%r8)

    # Advance to next row
    lea (%rdx, %rdi, 8), %rdx  # A += m * sizeof(double)
    add $8, %r10              # r += sizeof(double)
    add $8, %r8               # q += sizeof(double)

    dec %rsi
    jnz .L_outer_loop

.L_done:
    vzeroupper
    ret

.size bicg, .-bicg
