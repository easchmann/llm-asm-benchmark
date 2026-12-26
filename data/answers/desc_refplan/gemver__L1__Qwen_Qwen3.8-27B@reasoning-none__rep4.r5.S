.text
.globl gemver
.type gemver, @function

# System V AMD64 ABI:
#   %rdi = n, %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
#   %xmm0 = alpha, %xmm1 = beta
#   8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11

    # Arguments are now at:
    #   64(%rsp) = w, 72(%rsp) = x, 80(%rsp) = y, 88(%rsp) = z
    movq    64(%rsp), %r10       # w
    movq    72(%rsp), %r11       # x
    movq    80(%rsp), %rbx       # y
    movq    88(%rsp), %r12       # z

    # Save alpha/beta
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)       # alpha
    movsd   %xmm1, 8(%rsp)       # beta

    # n4 = n & ~3
    movq    %rdi, %r15
    andq    $-4, %r15

    # ===== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] =====
    xorq    %r14, %r14           # row index i
.Ls1_outer:
    cmpq    %rdi, %r14
    jge     .Ls1_done

    # Row pointer: A + i*n*8
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13

    # Load u1[i], u2[i]
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rdx, %rax), %xmm0
    movsd   (%r8, %rax), %xmm1
    vpbroadcastq  %xmm0, %ymm0
    vpbroadcastq  %xmm1, %ymm1

    xorq    %rax, %rax
.Ls1_vec:
    cmpq    %r15, %rax
    jge     .Ls1_tail
    vmovupd (%rcx, %rax, 8), %ymm2
    vmovupd (%r9, %rax, 8), %ymm3
    vmulpd  %ymm0, %ymm2, %ymm4
    vmulpd  %ymm1, %ymm3, %ymm5
    vmovupd (%r13, %rax, 8), %ymm6
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r13, %rax, 8)
    addq    $4, %rax
    jmp     .Ls1_vec

.Ls1_tail:
    movq    %r15, %rax
.Ls1_tail_loop:
    cmpq    %rdi, %rax
    jge     .Ls1_next_row
    movq    %rax, %r12
    shlq    $3, %r12
    movq    %r14, %r13
    shlq    $3, %r13
    movsd   (%rdx, %r13), %xmm0
    movsd   (%r8, %r13), %xmm1
    movsd   (%rcx, %r12), %xmm2
    movsd   (%r9, %r12), %xmm3
    # A row pointer
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13
    movsd   (%r13, %r12), %xmm4
    vmulpd  %xmm0, %xmm2, %xmm5
    vmulpd  %xmm1, %xmm3, %xmm6
    vaddpd  %xmm5, %xmm4, %xmm4
    vaddpd  %xmm6, %xmm4, %xmm4
    movsd   %xmm4, (%r13, %r12)
    addq    $1, %rax
    jmp     .Ls1_tail_loop

.Ls1_next_row:
    addq    $1, %r14
    jmp     .Ls1_outer
.Ls1_done:

    # ===== Step 2: x += beta * A^T y =====
    xorq    %r14, %r14           # row index r
.Ls2_outer:
    cmpq    %rdi, %r14
    jge     .Ls2_done

    # t = beta * y[r]
    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rbx, %rax), %xmm0
    movsd   8(%rsp), %xmm1
    vmulpd  %xmm1, %xmm0, %xmm0
    vpbroadcastq  %xmm0, %ymm0

    # Row pointer: A + r*n*8
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13

    xorq    %rax, %rax
.Ls2_vec:
    cmpq    %r15, %rax
    jge     .Ls2_tail
    vmovupd (%r13, %rax, 8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r11, %rax, 8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .Ls2_vec

.Ls2_tail:
    movq    %r15, %rax
.Ls2_tail_loop:
    cmpq    %rdi, %rax
    jge     .Ls2_next_row
    movq    %rax, %r12
    shlq    $3, %r12
    movq    %r14, %r13
    shlq    $3, %r13
    movsd   (%rbx, %r13), %xmm0
    movsd   8(%rsp), %xmm1
    vmulpd  %xmm1, %xmm0, %xmm0
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13
    movsd   (%r13, %r12), %xmm2
    vmulpd  %xmm0, %xmm2, %xmm2
    movsd   (%r11, %r12), %xmm3
    vaddpd  %xmm2, %xmm3, %xmm3
    movsd   %xmm3, (%r11, %r12)
    addq    $1, %rax
    jmp     .Ls2_tail_loop

.Ls2_next_row:
    addq    $1, %r14
    jmp     .Ls2_outer
.Ls2_done:

    # ===== Step 3: x += z =====
    xorq    %rax, %rax
.Ls3_vec:
    cmpq    %r15, %rax
    jge     .Ls3_tail
    vmovupd (%r12, %rax, 8), %ymm0
    vmovupd (%r11, %rax, 8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11, %rax, 8)
    addq    $4, %rax
    jmp     .Ls3_vec

.Ls3_tail:
    movq    %r15, %rax
.Ls3_tail_loop:
    cmpq    %rdi, %rax
    jge     .Ls3_done
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%r12), %xmm0
    movsd   (%r11, %r12), %xmm1
    vaddpd  %xmm0, %xmm1, %xmm1
    movsd   %xmm1, (%r11, %r12)
    addq    $1, %rax
    jmp     .Ls3_tail_loop
.Ls3_done:

    # ===== Step 4: w += alpha * A x =====
    xorq    %r14, %r14           # row index i
.Ls4_outer:
    cmpq    %rdi, %r14
    jge     .Ls4_done

    # Row pointer: A + i*n*8
    movq    %rdi, %rax
    imulq   %r14, %rax
    imulq   $8, %rax
    leaq    (%rsi, %rax), %r13

    vpxor   %ymm0, %ymm0, %ymm0
    xorpd   %xmm5, %xmm5

    xorq    %rax, %rax
.Ls4_vec:
    cmpq    %r15, %rax
    jge     .Ls4_tail
    vmovupd (%r13, %rax, 8), %ymm1
    vmovupd (%r11, %rax, 8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Ls4_vec

.Ls4_tail:
    movq    %r15, %rax
.Ls4_tail_loop:
    cmpq    %rdi, %rax
    jge     .Ls4_reduce
    movq    %rax, %r12
    shlq    $3, %r12
    movsd   (%r13, %r12), %xmm1
    movsd   (%r11, %r12), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddpd  %xmm3, %xmm5, %xmm5
    addq    $1, %rax
    jmp     .Ls4_tail_loop

.Ls4_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vhaddpd %xmm0, %xmm0, %xmm2
    vhaddpd %xmm1, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm2, %xmm2

    movq    %r14, %rax
    shlq    $3, %rax
    movsd   (%r10, %rax), %xmm0
    movsd   0(%rsp), %xmm1
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    movsd   %xmm0, (%r10, %rax)

    addq    $1, %r14
    jmp     .Ls4_outer
.Ls4_done:

    vzeroupper
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
