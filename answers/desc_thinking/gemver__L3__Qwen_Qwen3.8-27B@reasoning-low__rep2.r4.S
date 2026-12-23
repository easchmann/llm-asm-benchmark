    .globl gemver
    .text
    .type gemver, @function
    .p2align 4

gemver:
    push %rbp
    mov %rsp, %rbp
    sub $160, %rsp

    # Save callee-saved registers
    mov %r12, -8(%rbp)
    mov %r13, -16(%rbp)
    mov %r14, -24(%rbp)
    mov %r15, -32(%rbp)
    movsd %xmm6, -40(%rbp)
    movsd %xmm7, -48(%rbp)

    # Save parameters
    # System V ABI: int/ptr in rdi,rsi,rdx,rcx,r8,r9; float in xmm0,xmm1
    # Stack args: w, x, y, z at 16(%rbp), 24(%rbp), 32(%rbp), 40(%rbp)
    mov %rdi, -56(%rbp)         # n
    movsd %xmm0, -64(%rbp)     # alpha
    movsd %xmm1, -72(%rbp)     # beta
    mov %rsi, -80(%rbp)        # A
    mov %rdx, -88(%rbp)        # u1
    mov %rcx, -96(%rbp)        # v1
    mov %r8, -104(%rbp)        # u2
    mov %r9, -112(%rbp)        # v2
    mov 16(%rbp), %r10         # w
    mov %r10, -120(%rbp)
    mov 24(%rbp), %r10         # x
    mov %r10, -128(%rbp)
    mov 32(%rbp), %r10         # y
    mov %r10, -136(%rbp)
    mov 40(%rbp), %r10         # z
    mov %r10, -144(%rbp)

    # ============================================================
    # STEP 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    mov -56(%rbp), %rax        # n
    mov -80(%rbp), %rcx       # A
    mov -88(%rbp), %rdx       # u1
    mov -96(%rbp), %r8        # v1
    mov -104(%rbp), %r9       # u2
    mov -112(%rbp), %r10      # v2

    mov %rax, %r11
    sal $3, %r11              # r11 = n*8 (row stride in bytes)

    mov %rcx, %r13            # r13 = running A row pointer
    xor %r12d, %r12d          # i = 0

.step1_outer:
    cmp %rax, %r12
    jge .step1_done

    # Load and broadcast the row scalars
    movsd (%rdx, %r12, 8), %xmm6    # u1[i]
    movsd (%r9, %r12, 8), %xmm7     # u2[i]
    vmovddup %xmm6, %xmm6           # broadcast u1[i] within 128 bits
    vinsertf128 $1, %xmm6, %ymm6, %ymm6  # broadcast to 256 bits
    vmovddup %xmm7, %xmm7           # broadcast u2[i] within 128 bits
    vinsertf128 $1, %xmm7, %ymm7, %ymm7  # broadcast to 256 bits

    # Set up v1/v2 pointers (reset each row)
    mov %r8, %rsi
    mov %r10, %rdi

    # Vectorized inner loop: process 4 doubles at a time
    mov %rax, %r14
    shr $2, %r14              # n/4 iterations

.step1_vec:
    test %r14, %r14
    jz .step1_vec_done
    vmovupd (%r13), %ymm0
    vmovupd (%rsi), %ymm1
    vmovupd (%rdi), %ymm2
    vmulpd %ymm6, %ymm1, %ymm1
    vmulpd %ymm7, %ymm2, %ymm2
    vaddpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%r13)
    add $32, %r13
    add $32, %rsi
    add $32, %rdi
    dec %r14
    jmp .step1_vec

.step1_vec_done:
    # Scalar tail for remaining elements
    mov -56(%rbp), %r15
    and $3, %r15              # n % 4

.step1_scalar:
    test %r15, %r15
    jz .step1_row_done
    movsd (%r13), %xmm0
    movsd (%rsi), %xmm1
    movsd (%rdi), %xmm2
    mulsd %xmm6, %xmm1        # u1[i] * v1[j]
    mulsd %xmm7, %xmm2        # u2[i] * v2[j]
    addsd %xmm1, %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%r13)
    add $8, %r13
    add $8, %rsi
    add $8, %rdi
    dec %r15
    jmp .step1_scalar

.step1_row_done:
    inc %r12
    jmp .step1_outer
.step1_done:

    # ============================================================
    # STEP 2: x[i] += beta * (A^T * y)[i] + z[i]
    # (A^T * y)[i] = sum_j A[j*n + i] * y[j]
    # ============================================================
    mov -56(%rbp), %rax        # n
    mov -80(%rbp), %rcx       # A
    mov -128(%rbp), %rdx      # x
    mov -136(%rbp), %r8       # y
    mov -144(%rbp), %r9       # z
    movsd -72(%rbp), %xmm4    # beta

    mov %rax, %r10
    sal $3, %r10              # row stride = n*8

    # Process 4 columns at a time using a running byte offset
    mov %rax, %r12
    shr $2, %r12              # number of 4-column groups
    xor %r15d, %r15d          # byte offset (0, 32, 64, ...)

.step2_outer:
    test %r12, %r12
    jz .step2_outer_done

    # A base for this column group: A + offset
    lea (%rcx, %r15), %r14

    # Accumulate dot products over all rows
    vpxor %ymm0, %ymm0, %ymm0
    mov %rax, %r13            # j counter
    mov %r8, %r11             # y pointer

.step2_inner:
    test %r13, %r13
    jz .step2_inner_done
    vmovupd (%r14), %ymm1     # 4 consecutive A elements (row j, cols 4g..4g+3)
    movsd (%r11), %xmm2       # y[j]
    vmovddup %xmm2, %xmm2     # broadcast y[j] within 128 bits
    vinsertf128 $1, %xmm2, %ymm2, %ymm2  # broadcast to 256 bits
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add %r10, %r14            # advance to next row
    add $8, %r11
    dec %r13
    jmp .step2_inner

.step2_inner_done:
    # Update x[4g..4g+3] += beta * sums + z[4g..4g+3]
    lea (%rdx, %r15), %r14    # x + offset
    lea (%r9, %r15), %r11     # z + offset
    vmovupd (%r14), %ymm1
    vmovupd (%r11), %ymm2
    vmovddup %xmm4, %xmm4     # broadcast beta within 128 bits
    vinsertf128 $1, %xmm4, %ymm4, %ymm4  # broadcast beta to 256 bits
    vmulpd %ymm0, %ymm4, %ymm1
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd (%r14), %ymm1, %ymm1
    vmovupd %ymm1, (%r14)

    add $32, %r15
    dec %r12
    jmp .step2_outer
.step2_outer_done:

    # Handle remainder columns (n % 4)
    mov -56(%rbp), %rax
    and $3, %rax
    jz .step2_done

    # First remainder column index = (n/4)*4
    mov -56(%rbp), %r12
    shr $2, %r12
    sal $2, %r12

.step2_rem:
    test %rax, %rax
    jz .step2_done

    # Dot product of column r12 with y
    vpxor %xmm0, %xmm0, %xmm0
    lea (%rcx, %r12, 8), %r14   # A + col (first row)
    mov %r8, %r11               # y pointer
    mov -56(%rbp), %r13         # inner loop count = n

.step2_rem_inner:
    test %r13, %r13
    jz .step2_rem_inner_done
    movsd (%r14), %xmm1
    mulsd (%r11), %xmm1
    addsd %xmm1, %xmm0
    add %r10, %r14
    add $8, %r11
    dec %r13
    jmp .step2_rem_inner

.step2_rem_inner_done:
    # x[col] += beta * sum + z[col]
    mulsd -72(%rbp), %xmm0
    addsd (%rdx, %r12, 8), %xmm0
    addsd (%r9, %r12, 8), %xmm0
    movsd %xmm0, (%rdx, %r12, 8)

    inc %r12
    dec %rax
    jmp .step2_rem
.step2_done:

    # ============================================================
    # STEP 3: w[i] += alpha * (A * x_updated)[i]
    # (A * x)[i] = sum_j A[i*n + j] * x[j]
    # ============================================================
    mov -56(%rbp), %rax        # n
    mov -80(%rbp), %rcx       # A
    mov -120(%rbp), %rdx      # w
    mov -128(%rbp), %r8       # x (updated in step 2)
    movsd -64(%rbp), %xmm4    # alpha

    mov %rax, %r10
    sal $3, %r10              # row stride

    mov %rcx, %r13            # running A row pointer
    xor %r12d, %r12d          # i = 0

.step3_outer:
    cmp %rax, %r12
    jge .step3_done

    # Dot product of row i with x
    vpxor %ymm0, %ymm0, %ymm0
    mov %r8, %r15             # x pointer (start)

    # Vectorized part
    mov %rax, %r14
    shr $2, %r14              # n/4

.step3_vec:
    test %r14, %r14
    jz .step3_vec_done
    vmovupd (%r13), %ymm1
    vmovupd (%r15), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add $32, %r13
    add $32, %r15
    dec %r14
    jmp .step3_vec

.step3_vec_done:
    # Scalar tail
    mov -56(%rbp), %r14
    and $3, %r14              # n % 4

.step3_scalar:
    test %r14, %r14
    jz .step3_scalar_done
    movsd (%r13), %xmm1
    mulsd (%r15), %xmm1
    addsd %xmm1, %xmm0
    add $8, %r13
    add $8, %r15
    dec %r14
    jmp .step3_scalar

.step3_scalar_done:
    # Horizontal sum of ymm0: [s0, s1, s2, s3] -> s0+s1+s2+s3
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0      # [s0+s2, s1+s3]
    shufpd $1, %xmm0, %xmm1         # [s1+s3, s0+s2]
    addsd %xmm1, %xmm0              # s0+s1+s2+s3

    # w[i] += alpha * sum
    mulsd %xmm4, %xmm0
    addsd (%rdx, %r12, 8), %xmm0
    movsd %xmm0, (%rdx, %r12, 8)

    inc %r12
    jmp .step3_outer
.step3_done:

    vzeroupper

    # Restore callee-saved registers
    mov -8(%rbp), %r12
    mov -16(%rbp), %r13
    mov -24(%rbp), %r14
    mov -32(%rbp), %r15
    movsd -40(%rbp), %xmm6
    movsd -48(%rbp), %xmm7

    leave
    ret
    .size gemver, .-gemver
