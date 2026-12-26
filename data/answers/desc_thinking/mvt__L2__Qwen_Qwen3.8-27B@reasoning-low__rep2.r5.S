.globl mvt
.text
.code64
.type mvt, @function
.align 16
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = x1
    movq %rdx, %r14      # r14 = x2
    movq %rcx, %r15      # r15 = y_1
    movq %r8, %rbx       # rbx = y_2
                         # %r9 = A

    # %r10 = n * 8 (row stride in bytes)
    movq %r12, %r10
    shlq $3, %r10

    # ========== Part 1: x1[i] += dot(A[i,:], y_1) ==========
    xorl %eax, %eax          # i = 0
    movq %r9, %rdx           # rdx = &A[0]

.Lp1_outer:
    vpxor %ymm0, %ymm0, %ymm0       # accumulator = 0
    movq %r15, %rcx                 # rcx = &y_1[0]
    movq %r12, %r11                 # r11 = n

.Lp1_vec:
    cmpq $4, %r11
    jb .Lp1_scalar
    vmovupd (%rdx), %ymm1
    vmovupd (%rcx), %ymm2
    vmulpd %ymm1, %ymm2, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rdx
    addq $32, %rcx
    subq $4, %r11
    jmp .Lp1_vec

.Lp1_scalar:
    testq %r11, %r11
    je .Lp1_horiz
.Lp1_scalar_loop:
    vmovsd (%rdx), %xmm1
    vmulsd (%rcx), %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    addq $8, %rdx
    addq $8, %rcx
    decq %r11
    jne .Lp1_scalar_loop

.Lp1_horiz:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    # xmm0 = [p0+p2, p1+p3]
    movaps %xmm0, %xmm1
    psrldq $8, %xmm1
    addsd %xmm1, %xmm0
    # xmm0[0] = total dot product
    vmovsd (%r13, %rax, 8), %xmm2
    vaddsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r13, %rax, 8)

    incq %rax
    # rdx already at start of next row
    cmpq %r12, %rax
    jb .Lp1_outer

    # ========== Part 2: x2 += A^T * y_2 ==========
    # for each row k: x2[j] += y_2[k] * A[k][j]
    xorl %eax, %eax          # k = 0
    movq %r9, %rdx           # rdx = &A[0]

.Lp2_outer:
    movq %r14, %rcx                          # rcx = &x2[0]
    movq %r12, %r11                          # r11 = n
    vmovsd (%rbx, %rax, 8), %xmm1           # load y2[k]
    vbroadcastsd %xmm1, %ymm1               # ymm1 = [y2[k]]*4

.Lp2_inner_vec:
    cmpq $4, %r11
    jb .Lp2_inner_scalar
    vmovupd (%rcx), %ymm2
    vmovupd (%rdx), %ymm3
    vmulpd %ymm3, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rcx)
    addq $32, %rcx
    addq $32, %rdx
    subq $4, %r11
    jmp .Lp2_inner_vec

.Lp2_inner_scalar:
    testq %r11, %r11
    je .Lp2_next_row
.Lp2_inner_scalar_loop:
    vmovsd (%rcx), %xmm2
    vmovsd (%rdx), %xmm3
    vmulsd %xmm3, %xmm1, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%rcx)
    addq $8, %rcx
    addq $8, %rdx
    decq %r11
    jne .Lp2_inner_scalar_loop

.Lp2_next_row:
    # rdx already at start of next row
    incq %rax
    cmpq %r12, %rax
    jb .Lp2_outer

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size mvt, .-mvt
