    .globl gemver
    .text
    .p2align 4
gemver:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move scalar args to callee-saved xmm
    # alpha in %rsi (as bits), beta in %rdx (as bits)
    movq    %rsi, %xmm6       # alpha bits
    movq    %rdx, %xmm7       # beta bits

    # Pointers:
    # %rcx = A, %r8 = u1, %r9 = v1
    # stack: u2, v2, w, x, y, z
    movq    %rcx, %r12        # A
    movq    %r8,  %r13        # u1
    movq    %r9,  %r14        # v1
    movq    (%rsp), %r15      # u2
    movq    8(%rsp), %rbx     # v2

    movq    %rdi, %r10        # r10 = n

    # ---------- Phase 1: A = A + u1 v1^T + u2 v2^T ----------
    # For i in 0..n-1:
    #   For j in 0..n-1:
    #     A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]

    movq    $0, %r11
.L1_outer:
    cmpq    %r10, %r11
    jge     .L1_done

    # i = %r11
    # Load u1[i] and u2[i]
    leaq    (,%r11,8), %rax   # offset = i*8
    movsd   (%r13,%rax), %xmm0  # u1[i]
    movsd   (%r15,%rax), %xmm1  # u2[i]
    vbroadcastsd %xmm0, %ymm0   # broadcast u1[i]
    vbroadcastsd %xmm1, %ymm1   # broadcast u2[i]

    # Inner loop over j
    movq    $0, %r8
    # base A for row i: A + i*n*8
    movq    %r11, %rdx
    imulq   %r10, %rdx          # rdx = i*n
    leaq    (,%rdx,8), %rax     # rax = i*n*8
    leaq    (%r12,%rax), %r9    # r9 = pointer to A[i][0]

.L1_inner:
    cmpq    %r10, %r8
    jge     .L1_tail
    cmpq    $4, %r8
    jae     .L1_tail

    # Load 4 v1[j], v2[j]
    leaq    (,%r8,8), %rax
    vmovupd (%r14,%rax), %ymm2  # v1[j..j+3]
    vmovupd (%rbx,%rax), %ymm3  # v2[j..j+3]

    # Load 4 A[i][j..j+3]
    vmovupd (%r9,%rax), %ymm4

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd  %ymm0, %ymm2, %ymm2   # u1_i * v1_vec
    vmulpd  %ymm1, %ymm3, %ymm3   # u2_i * v2_vec
    vaddpd  %ymm2, %ymm3, %ymm3   # sum
    vaddpd  %ymm3, %ymm4, %ymm4   # A += sum

    # Store back
    vmovupd %ymm4, (%r9,%rax)

    addq    $4, %r8
    jmp     .L1_inner

.L1_tail:
    # Handle remaining j elements (scalar)
.L1_tail_loop:
    cmpq    %r10, %r8
    jge     .L1_next_i

    # j = %r8
    movsd   (%r14,%r8,8), %xmm2   # v1[j]
    movsd   (%rbx,%r8,8), %xmm3   # v2[j]
    movsd   (%r9,%r8,8), %xmm4    # A[i][j]

    # Reload u1[i] and u2[i] since they may have been clobbered
    movsd   (%r13,%r11,8), %xmm5  # u1[i]
    movsd   (%r15,%r11,8), %xmm1  # u2[i]

    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    mulsd   %xmm2, %xmm5          # u1[i] * v1[j]
    mulsd   %xmm3, %xmm1          # u2[i] * v2[j]
    addsd   %xmm5, %xmm1          # sum
    addsd   %xmm1, %xmm4          # A[i][j] += sum
    movsd   %xmm4, (%r9,%r8,8)

    addq    $1, %r8
    jmp     .L1_tail_loop

.L1_next_i:
    addq    $1, %r11
    jmp     .L1_outer

.L1_done:
    # End phase 1

    # ---------- Phase 2: x = x + beta * A^T * y + z ----------
    # Need w, x, y, z from stack
    # r10 = n (saved earlier)
    movq    16(%rsp), %r15        # w
    movq    24(%rsp), %rbx        # x
    movq    32(%rsp), %r8         # y
    movq    40(%rsp), %r9         # z
    # r12 = A

    # For i_chunk in 0..n-1 step 4:
    #   acc = 0
    #   For k in 0..n-1:
    #     acc += y[k] * A[k][i_vec]
    #   x[i_vec] += beta * acc + z[i_vec]

    movq    $0, %rax              # rax = i_chunk
.L2_outer:
    cmpq    %r10, %rax            # compare with n
    jge     .L2_done

    # Check if we have at least 4 elements for vector
    movq    %r10, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jb      .L2_tail

    # Vector path for i_chunk .. i_chunk+3
    vzeroall %ymm0                 # acc_vec = 0
    leaq    (,%rax,8), %rdx       # offset = i_chunk*8

    movq    $0, %rcx              # k counter
.L2_inner:
    cmpq    %r10, %rcx
    jge     .L2_finish_vec

    # k = %rcx
    # Load y[k], broadcast
    movsd   (%r8,%rcx,8), %xmm1   # y[k]
    vbroadcastsd %xmm1, %ymm1

    # Load A[k][i_chunk..i_chunk+3]
    # A[k*n + i_chunk..i_chunk+3]
    movq    %rcx, %rdx
    imulq   %r10, %rdx            # rdx = k*n
    leaq    (,%rdx,8), %rdx       # rdx = k*n*8
    leaq    (%r12,%rdx), %rdx     # rdx = A[k][0]
    leaq    (%rax,8), %rsi
    leaq    (%rdx,%rsi), %rdx     # rdx = A[k][i_chunk]

    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $1, %rcx
    jmp     .L2_inner

.L2_finish_vec:
    # acc_vec in %ymm0
    # Load z[i_chunk..i_chunk+3]
    leaq    (,%rax,8), %rdx
    vmovupd (%r9,%rdx), %ymm1     # z_vec

    # beta * acc + z
    vmulpd  %ymm7, %ymm0, %ymm0   # beta * acc
    vaddpd  %ymm1, %ymm0, %ymm0   # + z

    # Load x[i_chunk..i_chunk+3]
    vmovupd (%rbx,%rdx), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1   # x += beta*acc + z

    # Store
    vmovupd %ymm1, (%rbx,%rdx)

    addq    $4, %rax
    jmp     .L2_outer

.L2_tail:
    # Scalar path for remaining i elements
.L2_tail_loop:
    cmpq    %r10, %rax
    jge     .L2_done

    # i = %rax
    # Compute dot product: sum_{k=0}^{n-1} A[k][i] * y[k]
    xorps   %xmm0, %xmm0          # acc_scalar = 0 (in xmm0)
    movq    $0, %rcx
.L2_tail_inner:
    cmpq    %r10, %rcx
    jge     .L2_tail_finish

    # k = %rcx
    movsd   (%r8,%rcx,8), %xmm1    # y[k]
    # A[k*n + i]
    movq    %rcx, %rdx
    imulq   %r10, %rdx
    leaq    (,%rdx,8), %rdx
    leaq    (%r12,%rdx), %rdx
    leaq    (%rax,8), %rsi
    leaq    (%rdx,%rsi), %rdx
    movsd   (%rdx), %xmm2
    vfmaddsd %xmm1, %xmm2, %xmm0

    addq    $1, %rcx
    jmp     .L2_tail_inner

.L2_tail_finish:
    # xmm0 = dot product
    # x[i] += beta * dot + z[i]
    leaq    (,%rax,8), %rdx
    movsd   (%r9,%rdx), %xmm1       # z[i]
    mulsd   %xmm7, %xmm0, %xmm0    # beta * dot
    addsd   %xmm1, %xmm0, %xmm0    # + z[i]
    movsd   (%rbx,%rdx), %xmm1
    addsd   %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%rbx,%rdx)

    addq    $1, %rax
    jmp     .L2_tail

.L2_done:
    # End phase 2

    # ---------- Phase 3: w = w + alpha * A * x ----------
    # For i in 0..n-1:
    #   dot = sum_{j=0}^{n-1} A[i][j] * x[j]
    #   w[i] += alpha * dot

    # r15 = w, rbx = x, r12 = A, r10 = n
    movq    $0, %rax              # i counter
.L3_outer:
    cmpq    %r10, %rax
    jge     .L3_done

    # i = %rax
    # Compute dot product: sum_{j=0}^{n-1} A[i][j] * x[j]
    # Vectorize over j

    # A_row = A + i*n*8
    movq    %rax, %rdx
    imulq   %r10, %rdx
    leaq    (,%rdx,8), %rdx
    leaq    (%r12,%rdx), %rdx     # rdx = A[i][0]

    vzeroall %ymm0                 # acc_vec = 0
    movq    $0, %rcx              # j counter

.L3_inner:
    cmpq    %r10, %rcx
    jge     .L3_tail
    cmpq    $4, %rcx
    jae     .L3_tail

    # Load 4 A[i][j..j+3] and 4 x[j..j+3]
    leaq    (,%rcx,8), %rsi
    vmovupd (%rdx,%rsi), %ymm1    # A[i][j..j+3]
    vmovupd (%rbx,%rsi), %ymm2    # x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0

    addq    $4, %rcx
    jmp     .L3_inner

.L3_tail:
    # Scalar remainder
.L3_tail_loop:
    cmpq    %r10, %rcx
    jge     .L3_finish

    leaq    (,%rcx,8), %rsi
    movsd   (%rdx,%rsi), %xmm1    # A[i][j]
    movsd   (%rbx,%rsi), %xmm2    # x[j]
    vfmaddsd %xmm1, %xmm2, %xmm0

    addq    $1, %rcx
    jmp     .L3_tail_loop

.L3_finish:
    # Reduce ymm0 to scalar
    # ymm0 = [a, b, c, d]
    # Sum: a+b+c+d
    # Extract high 128 bits
    vextractf128 $1, %ymm0, %xmm1  # xmm1 = [c, d]
    vmovapd   %ymm0, %xmm0         # xmm0 = [a, b]
    vhaddpd   %xmm0, %xmm1, %xmm0 # xmm0 = [a+b, c+d]
    vhaddpd   %xmm0, %xmm0, %xmm0 # xmm0 = [a+b+c+d, a+b+c+d]
    # xmm0 low = dot product

    # w[i] += alpha * dot
    leaq    (,%rax,8), %rsi
    mulsd   %xmm6, %xmm0, %xmm0   # alpha * dot (xmm6 = alpha)
    movsd   (%r15,%rsi), %xmm1    # w[i]
    addsd   %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r15,%rsi)

    addq    $1, %rax
    jmp     .L3_outer

.L3_done:
    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
