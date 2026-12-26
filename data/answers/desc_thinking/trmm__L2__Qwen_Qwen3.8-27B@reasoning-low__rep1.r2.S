    .text
    .globl trmm
    .type trmm, @function

trmm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11

    movq  %rdi, %r12            # r12 = m
    movq  %rsi, %r13            # r13 = n
    movq  %rdx, %r14            # r14 = A base pointer
    movq  %rcx, %r15            # r15 = B base pointer

    movsd %xmm0, %xmm1          # xmm1 = alpha (scalar)
    vbroadcastsd %xmm0, %ymm2   # ymm2 = [alpha, alpha, alpha, alpha]

    xorq  %rax, %rax            # i = 0

.Lrow_loop:
    cmpq  %r12, %rax
    jge   .Ldone

    # rbx = &B[i][0] = B + i*n*8
    movq  %r13, %r10
    imulq %rax, %r10            # r10 = i * n
    shlq  $3, %r10              # r10 = i * n * 8
    leaq  (%r15, %r10, 1), %rbx

    xorq  %rcx, %rcx            # col = 0

.Lj_loop:
    cmpq  %r13, %rcx
    jge   .Lnext_row

    # Check if 4 elements remain for vector path
    movq  %r13, %r10
    subq  %rcx, %r10
    cmpq  $4, %r10
    jl    .Lscalar_tail

    # ---- Vector: process 4 doubles at column rcx ----

    # rdx = &A[i+1][i] = A + ((i+1)*m + i) * 8
    leaq  1(%rax), %r11
    imulq %r12, %r11            # r11 = (i+1)*m
    addq  %rax, %r11            # r11 = (i+1)*m + i
    shlq  $3, %r11
    leaq  (%r14, %r11, 1), %rdx

    # r9 = &B[i+1][rcx] = B + ((i+1)*n + rcx) * 8
    leaq  1(%rax), %r11
    imulq %r13, %r11            # r11 = (i+1)*n
    addq  %rcx, %r11            # r11 = (i+1)*n + rcx
    shlq  $3, %r11
    leaq  (%r15, %r11, 1), %r9

    # ymm0 = alpha * B[i][rcx..rcx+3]
    leaq  (%rbx, %rcx, 8), %r10  # r10 = &B[i][rcx]
    vmulpd (%r10), %ymm2, %ymm0

    # k = i+1
    leaq  1(%rax), %r8

    # Strides
    movq  %r12, %r11
    shlq  $3, %r11              # r11 = m*8 (A row stride)
    movq  %r13, %r10
    shlq  $3, %r10              # r10 = n*8 (B row stride)

.Lk_loop:
    cmpq  %r12, %r8
    jge   .Lk_done

    # ymm1 = broadcast(A[k][i] * alpha)
    movsd (%rdx), %xmm0
    mulsd %xmm1, %xmm0
    vbroadcastsd %xmm0, %ymm1

    # ymm0 += ymm1 * B[k][rcx..rcx+3]
    vmulpd (%r9), %ymm1, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq  %r11, %rdx
    addq  %r10, %r9
    incq  %r8
    jmp   .Lk_loop

.Lk_done:
    # Store result back to B[i][rcx..rcx+3]
    leaq  (%rbx, %rcx, 8), %r10
    vmovupd %ymm0, (%r10)

    addq  $4, %rcx
    jmp   .Lj_loop

    # ---- Scalar tail: 1 to 3 remaining elements ----
.Lscalar_tail:
.Lscalar_j:
    cmpq  %r13, %rcx
    jge   .Lnext_row

    # acc = B[i][rcx]
    leaq  (%rbx, %rcx, 8), %r10
    movsd (%r10), %xmm0

    # rdx = &A[i+1][i]
    leaq  1(%rax), %r11
    imulq %r12, %r11
    addq  %rax, %r11
    shlq  $3, %r11
    leaq  (%r14, %r11, 1), %rdx

    # r9 = &B[i+1][rcx]
    leaq  1(%rax), %r11
    imulq %r13, %r11
    addq  %rcx, %r11
    shlq  $3, %r11
    leaq  (%r15, %r11, 1), %r9

    leaq  1(%rax), %r8          # k = i+1

    movq  %r12, %r11
    shlq  $3, %r11              # r11 = m*8
    movq  %r13, %r10
    shlq  $3, %r10              # r10 = n*8

.Lscalar_k:
    cmpq  %r12, %r8
    jge   .Lscalar_k_done

    # acc += A[k][i] * B[k][rcx]
    movsd (%rdx), %xmm3
    mulsd (%r9), %xmm3
    addsd %xmm3, %xmm0

    addq  %r11, %rdx
    addq  %r10, %r9
    incq  %r8
    jmp   .Lscalar_k

.Lscalar_k_done:
    # B[i][rcx] = acc * alpha
    mulsd %xmm1, %xmm0
    leaq  (%rbx, %rcx, 8), %r10
    movsd %xmm0, (%r10)

    addq  $1, %rcx
    jmp   .Lscalar_j

.Lnext_row:
    incq  %rax
    jmp   .Lrow_loop

.Ldone:
    vzeroupper
    popq  %r11
    popq  %r10
    popq  %r9
    popq  %r8
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

    .size trmm, .-trmm
