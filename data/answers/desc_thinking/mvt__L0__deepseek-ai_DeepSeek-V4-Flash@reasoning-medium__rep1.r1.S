/* mvt: compute x1 += A * y_1, x2 += A^T * y_2 */
.text
.globl mvt
mvt:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx            # n
    movq %rsi, %rbp            # x1
    movq %rdx, %r12            # x2
    movq %rcx, %r15            # y_1
    movq %r9, %r14             # A
    # r8 = y_2 (kept in place)

    movq %rbx, %r13
    shlq $3, %r13              # r13 = n * 8

    movq %rbx, %rdx
    andq $-4, %rdx             # rdx = n_vec = n & ~3

    # ------------------------------------------------------------------
    # First loop: x1[i] += sum_j A[i*n+j] * y_1[j]
    # ------------------------------------------------------------------
    xorq %r10, %r10            # i = 0
.L1_outer:
    cmpq %rbx, %r10
    jge .L1_end

    # row_ptr = A + i * n * 8
    movq %r10, %rax
    imulq %r13, %rax
    addq %r14, %rax
    movq %rax, %r9

    vxorpd %ymm0, %ymm0, %ymm0   # vector accumulator
    vxorpd %xmm4, %xmm4, %xmm4   # scalar accumulator for remainder

    # ----- vector part (j = 0..n_vec-1, step 4) -----
    xorq %r11, %r11            # j = 0
.L1_inner_vec:
    cmpq %rdx, %r11
    jge .L1_scalar_start
    vmovupd (%r9,%r11,8), %ymm1
    vmovupd (%r15,%r11,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq $4, %r11
    jmp .L1_inner_vec

    # ----- scalar remainder (j = n_vec..n-1) -----
.L1_scalar_start:
    cmpq %rbx, %r11
    jge .L1_finish_row
    vmovsd (%r9,%r11,8), %xmm1
    vmovsd (%r15,%r11,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm3
    vaddsd %xmm3, %xmm4, %xmm4
    incq %r11
    jmp .L1_scalar_start

.L1_finish_row:
    # reduce vector accumulator to scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # add scalar remainder sum
    vaddsd %xmm4, %xmm0, %xmm0
    # x1[i] += total sum
    vaddsd (%rbp,%r10,8), %xmm0, %xmm0
    vmovsd %xmm0, (%rbp,%r10,8)

    incq %r10
    jmp .L1_outer
.L1_end:

    # ------------------------------------------------------------------
    # Second loop: x2[i] += sum_j A[j*n+i] * y_2[j]
    # Reordered: for each j, x2[i] += y_2[j] * A[j*n+i]
    # ------------------------------------------------------------------
    xorq %r10, %r10            # j = 0
.L2_outer:
    cmpq %rbx, %r10
    jge .L2_end

    # load y_2[j] and broadcast
    vmovsd (%r8,%r10,8), %xmm0
    vbroadcastsd %xmm0, %ymm1

    # row_ptr = A + j * n * 8
    movq %r10, %rax
    imulq %r13, %rax
    addq %r14, %rax
    movq %rax, %r9

    # vector part: i = 0..n_vec-1, step 4
    xorq %r11, %r11
.L2_inner_vec:
    cmpq %rdx, %r11
    jge .L2_scalar_start
    vmovupd (%r9,%r11,8), %ymm2       # A[j*n+i]
    vmovupd (%r12,%r11,8), %ymm3       # x2[i]
    vmulpd %ymm1, %ymm2, %ymm2        # A * y_2[j]
    vaddpd %ymm2, %ymm3, %ymm3        # x2[i] += A * y_2[j]
    vmovupd %ymm3, (%r12,%r11,8)
    addq $4, %r11
    jmp .L2_inner_vec

    # scalar remainder
.L2_scalar_start:
    cmpq %rbx, %r11
    jge .L2_finish_j
    vmovsd (%r9,%r11,8), %xmm2        # A[j*n+i]
    vmulsd %xmm0, %xmm2, %xmm2        # A * y_2[j]
    vaddsd (%r12,%r11,8), %xmm2, %xmm2
    vmovsd %xmm2, (%r12,%r11,8)
    incq %r11
    jmp .L2_scalar_start

.L2_finish_j:
    incq %r10
    jmp .L2_outer
.L2_end:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
