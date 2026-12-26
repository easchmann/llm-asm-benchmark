.section .text
.globl bicg
.type bicg, @function
bicg:
    # Load 7th argument (r) from stack
    mov r10, [rsp+8]

    # Zero output vector s (length m)
    # rdi = m, rcx = s
    xor rax, rax
    vxorpd ymm0, ymm0, ymm0
    mov r11, rdi
    and r11, -4                 # r11 = m & -4 (vector loop limit)

    test r11, r11
    jz .L_scalar_zero_s
.L_vec_zero_s:
    vmovupd (rcx, rax, 8), ymm0
    add rax, 4
    cmp rax, r11
    jl .L_vec_zero_s

.L_scalar_zero_s:
    cmp rax, rdi
    jge .L_s_zero_done
.L_scalar_zero_loop:
    vmovsd (rcx, rax, 8), xmm0
    inc rax
    cmp rax, rdi
    jl .L_scalar_zero_loop
.L_s_zero_done:

    # Outer loop over rows (n iterations)
    # rsi = n (row counter)
    # rdx = A (current row pointer)
    # r10 = r (current element pointer)
    # r8  = q (current element pointer)
    test rsi, rsi
    jz .L_done

.L_outer_loop:
    # Broadcast r[i] to ymm3 for vector part
    vbroadcastsd ymm3, (r10)

    # Accumulators for q[i]: ymm2 (vector), xmm1 (scalar)
    vxorpd ymm2, ymm2, ymm2
    vxorpd xmm1, xmm1, xmm1

    # Vectorized inner loop over columns (step 4)
    xor rax, rax
    test r11, r11
    jz .L_scalar_inner

.L_vec_inner:
    # Load A[i, j..j+3]
    vmovupd ymm4, (rdx, rax, 8)
    # Load p[j..j+3]
    vmovupd ymm5, (r9, rax, 8)
    # ymm2 += A * p
    vfmadd231pd ymm2, ymm4, ymm5

    # Load s[j..j+3], update s += A * r[i], store
    vmovupd ymm5, (rcx, rax, 8)
    vfmadd231pd ymm5, ymm4, ymm3
    vmovupd (rcx, rax, 8), ymm5

    add rax, 4
    cmp rax, r11
    jl .L_vec_inner

    # Scalar cleanup for remaining columns
    # Load r[i] once for scalar part
    vmovsd xmm3, (r10)

.L_scalar_inner:
    cmp rax, rdi
    jge .L_inner_done

.L_scalar_loop:
    # Load A[i, j] and p[j]
    vmovsd xmm4, (rdx, rax, 8)
    vmovsd xmm5, (r9, rax, 8)
    # Scalar accumulator for q[i]
    vmulsd xmm5, xmm4, xmm5
    vaddsd xmm1, xmm1, xmm5

    # Update s[j] += A[i, j] * r[i]
    vmulsd xmm5, xmm4, xmm3
    vmovsd xmm4, (rcx, rax, 8)
    vaddsd xmm4, xmm4, xmm5
    vmovsd (rcx, rax, 8), xmm4

    inc rax
    cmp rax, rdi
    jl .L_scalar_loop

.L_inner_done:
    # Reduce ymm2 (4 partial sums) to scalar and add to xmm1
    vextractf128 xmm3, ymm2, 1
    vaddpd xmm2, xmm2, xmm3
    vhaddpd xmm2, xmm2, xmm2
    vaddsd xmm1, xmm1, xmm2

    # Store q[i]
    vmovsd (r8), xmm1

    # Advance to next row
    lea rdx, [rdx + rdi*8]  # A += m * sizeof(double)
    add r10, 8              # r += sizeof(double)
    add r8, 8               # q += sizeof(double)

    dec rsi
    jnz .L_outer_loop

.L_done:
    vzeroupper
    ret

.size bicg, .-bicg
