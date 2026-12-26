    .text
    .globl gemver
    .type gemver, @function
gemver:
    # Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $8, %rsp               # Allocate 8 bytes for local vec_n, align stack

    # Save parameters
    mov %rdi, %r12             # n
    movaps %xmm0, %xmm14       # alpha
    movaps %xmm1, %xmm15       # beta
    mov %rsi, %rbx             # A

    # Compute vec_n = n & ~3
    mov %r12, %rax
    and $-4, %rax
    mov %rax, (%rsp)          # store vec_n

    # -------------------------------------------------------------
    # Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # u1=rdx, v1=rcx, u2=r8, v2=r9 (still in original registers)
    # -------------------------------------------------------------
    xor %r10, %r10            # i = 0
.L1_i_loop:
    cmp %r12, %r10
    jge .L1_done

    # Load u1[i], u2[i] and broadcast
    movsd (%rdx,%r10,8), %xmm2
    movsd (%r8,%r10,8), %xmm3
    vbroadcastsd %xmm2, %ymm2
    vbroadcastsd %xmm3, %ymm3

    # rowA = A + i*n*8
    mov %r10, %rax
    imul %r12, %rax
    lea (%rbx,%rax,8), %r13   # temporary row pointer (free register)

    xor %r11, %r11            # j = 0
    mov (%rsp), %rax          # vec_n
.L1_vec_loop:
    cmp %rax, %r11
    jge .L1_tail
    vmovupd (%rcx,%r11,8), %ymm0   # v1[j..j+3]
    vmovupd (%r9,%r11,8), %ymm1    # v2[j..j+3]
    vmulpd %ymm0, %ymm2, %ymm4     # u1[i]*v1
    vmulpd %ymm1, %ymm3, %ymm5     # u2[i]*v2
    vaddpd %ymm4, %ymm5, %ymm4     # sum
    vmovupd (%r13,%r11,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r13,%r11,8)
    add $4, %r11
    jmp .L1_vec_loop

.L1_tail:
    cmp %r12, %r11
    jge .L1_next_i
.L1_tail_loop:
    movsd (%rdx,%r10,8), %xmm0
    mulsd (%rcx,%r11,8), %xmm0
    movsd (%r8,%r10,8), %xmm1
    mulsd (%r9,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    addsd (%r13,%r11,8), %xmm0
    movsd %xmm0, (%r13,%r11,8)
    inc %r11
    cmp %r12, %r11
    jl .L1_tail_loop

.L1_next_i:
    inc %r10
    jmp .L1_i_loop
.L1_done:

    # -------------------------------------------------------------
    # Step 2: x[i] += beta * sum_j A[j][i]*y[j]  then x[i] += z[i]
    # Load pointers: x, y, z from stack
    # Stack layout after pushes+sub: (offsets from rsp)
    # 64(%rsp)=w, 72(%rsp)=x, 80(%rsp)=y, 88(%rsp)=z
    # -------------------------------------------------------------
    mov 72(%rsp), %r13        # x
    mov 80(%rsp), %r15        # y
    mov 88(%rsp), %rbp        # z

    # Loop over rows j of A
    xor %r10, %r10            # j = 0
.L2_j_loop:
    cmp %r12, %r10
    jge .L2_add_z

    # b_yj = beta * y[j]
    movsd (%r15,%r10,8), %xmm0
    mulsd %xmm15, %xmm0
    vbroadcastsd %xmm0, %ymm0

    # rowA = A + j*n*8
    mov %r10, %rax
    imul %r12, %rax
    lea (%rbx,%rax,8), %r14   # temporary row pointer

    xor %r11, %r11            # i = 0
    mov (%rsp), %rax
.L2_vec_loop:
    cmp %rax, %r11
    jge .L2_tail
    vmovupd (%r14,%r11,8), %ymm1   # A[j][i..i+3]
    vmovupd (%r13,%r11,8), %ymm2   # x[i..i+3]
    vfmadd231pd %ymm0, %ymm1, %ymm2 # x[i] += b_yj*A[j][i]
    vmovupd %ymm2, (%r13,%r11,8)
    add $4, %r11
    jmp .L2_vec_loop

.L2_tail:
    cmp %r12, %r11
    jge .L2_next_j
.L2_tail_loop:
    movsd (%r14,%r11,8), %xmm1
    mulsd %xmm0, %xmm1        # A[j][i]*b_yj
    addsd (%r13,%r11,8), %xmm1
    movsd %xmm1, (%r13,%r11,8)
    inc %r11
    cmp %r12, %r11
    jl .L2_tail_loop

.L2_next_j:
    inc %r10
    jmp .L2_j_loop

.L2_add_z:
    # Now add z[i] to x[i]
    xor %r10, %r10            # i = 0
.L2_z_loop:
    cmp %r12, %r10
    jge .L2_done
    # vector if i+4 <= n
    mov %r10, %rax
    add $4, %rax
    cmp %r12, %rax
    jg .L2_z_tail
    vmovupd (%r13,%r10,8), %ymm0
    vmovupd (%rbp,%r10,8), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r10,8)
    add $4, %r10
    jmp .L2_z_loop
.L2_z_tail:
    movsd (%r13,%r10,8), %xmm0
    addsd (%rbp,%r10,8), %xmm0
    movsd %xmm0, (%r13,%r10,8)
    inc %r10
    jmp .L2_z_loop
.L2_done:

    # -------------------------------------------------------------
    # Step 3: w[i] += alpha * sum_j A[i][j]*x[j]
    # Load w pointer from stack: 64(%rsp)
    # -------------------------------------------------------------
    mov 64(%rsp), %r14        # w

    xor %r10, %r10            # i = 0
.L3_i_loop:
    cmp %r12, %r10
    jge .L3_done

    # rowA = A + i*n*8
    mov %r10, %rax
    imul %r12, %rax
    lea (%rbx,%rax,8), %rbp   # temporary row pointer (z no longer needed)

    vxorpd %ymm0, %ymm0, %ymm0   # sum = 0
    xor %r11, %r11            # j = 0
    mov (%rsp), %rax
.L3_vec_loop:
    cmp %rax, %r11
    jge .L3_hadd
    vmovupd (%rbp,%r11,8), %ymm1   # A[i][j]
    vmovupd (%r13,%r11,8), %ymm2   # x[j]
    vfmadd231pd %ymm2, %ymm1, %ymm0  # sum += A[i][j]*x[j]
    add $4, %r11
    jmp .L3_vec_loop

.L3_hadd:
    # Horizontal add ymm0 to scalar (xmm0[0])
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm0, %xmm1, %xmm0   # xmm0 = low+high, two doubles
    vshufpd $1, %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0   # xmm0[0] = sum of all 4

.L3_tail:
    cmp %r12, %r11
    jge .L3_compute_w
.L3_tail_loop:
    movsd (%rbp,%r11,8), %xmm1
    mulsd (%r13,%r11,8), %xmm1
    addsd %xmm1, %xmm0
    inc %r11
    cmp %r12, %r11
    jl .L3_tail_loop

.L3_compute_w:
    # w[i] += alpha * sum
    movsd (%r14,%r10,8), %xmm1
    mulsd %xmm14, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14,%r10,8)

    inc %r10
    jmp .L3_i_loop
.L3_done:

    # Restore stack and registers
    add $8, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret
    .size gemver, .-gemver
