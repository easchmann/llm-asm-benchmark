    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq  %rbp
    movq   %rsp, %rbp

    pushq  %rbx
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    vmovapd %xmm0, %xmm12          # alpha
    vmovapd %xmm1, %xmm13          # beta

    movq   %rdi, %rbx              # n
    movq   %rsi, %r12              # A
    movq   %rdx, %r13              # u1
    movq   %rcx, %r14              # v1
    movq   %r8,  %r15              # u2
                                   # r9 still holds v2

    # ------------------------------------------------------------
    # A(i,j) += u1(i)*v1(j) + u2(i)*v2(j)
    # ------------------------------------------------------------
    xorl   %ecx, %ecx              # i = 0
.Lrow_outer:
    cmpq   %rbx, %rcx
    jge    .Lstep2_addz

    movq   %r12, %rdx
    movq   %rcx, %rax
    imulq  %rbx, %rax
    leaq   (%rdx,%rax,8), %rdx     # row pointer A + i*n*8

    vbroadcastsd (%r13,%rcx,8), %ymm0   # u1(i)
    vbroadcastsd (%r15,%rcx,8), %ymm1   # u2(i)

    xorl   %r8d, %r8d              # j = 0
.Lcol_loop:
    movq   %rbx, %rax
    subq   %r8, %rax
    cmpq   $4, %rax
    jl     .Lcol_tail

    leaq   (%rdx,%r8,8), %r10

    vmovupd (%r14,%r8,8), %ymm2    # v1(j..j+3)
    vmovupd (%r9,%r8,8),  %ymm3    # v2(j..j+3)

    vmulpd %ymm0, %ymm2, %ymm2
    vmulpd %ymm1, %ymm3, %ymm3
    vaddpd %ymm3, %ymm2, %ymm2

    vmovupd (%r10), %ymm4
    vaddpd %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r10)

    addq   $4, %r8
    jmp    .Lcol_loop

.Lcol_tail:
    cmpq   %rbx, %r8
    jge    .Lrow_next

    leaq   (%rdx,%r8,8), %r10

    vmovsd (%r14,%r8,8), %xmm2
    vmovsd (%r9,%r8,8),  %xmm3

    vmulsd %xmm0, %xmm2, %xmm2
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2

    vmovsd (%r10), %xmm4
    vaddsd %xmm4, %xmm2, %xmm2
    vmovsd %xmm2, (%r10)

    incq   %r8
    jmp    .Lcol_tail

.Lrow_next:
    incq   %rcx
    jmp    .Lrow_outer

    # ------------------------------------------------------------
    # Step 2: x += z, then x += beta * A^T * y
    # ------------------------------------------------------------
.Lstep2_addz:
    movq   24(%rbp), %r13          # x
    movq   32(%rbp), %r14          # y
    movq   40(%rbp), %r9           # z
    movq   16(%rbp), %r15          # w

    xorl   %ecx, %ecx              # i = 0
.Laddz_loop:
    movq   %rbx, %rax
    subq   %rcx, %rax
    cmpq   $4, %rax
    jl     .Laddz_tail

    vmovupd (%r13,%rcx,8), %ymm0
    vmovupd (%r9,%rcx,8),  %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rcx,8)

    addq   $4, %rcx
    jmp    .Laddz_loop

.Laddz_tail:
    cmpq   %rbx, %rcx
    jge    .Lstep2_outer

    vmovsd (%r13,%rcx,8), %xmm0
    vmovsd (%r9,%rcx,8),  %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r13,%rcx,8)

    incq   %rcx
    jmp    .Laddz_tail

.Lstep2_outer:
    xorl   %r8d, %r8d              # row index j
.Lstep2_row:
    cmpq   %rbx, %r8
    jge    .Lstep3_outer

    vmovsd (%r14,%r8,8), %xmm0
    vmulsd %xmm13, %xmm0, %xmm0    # beta * y(j)
    vbroadcastsd %xmm0, %ymm0

    movq   %r8, %rax
    imulq  %rbx, %rax
    leaq   (%r12,%rax,8), %r11     # row = A + j*n*8

    xorl   %ecx, %ecx              # i = 0
.Lstep2_col:
    movq   %rbx, %rax
    subq   %rcx, %rax
    cmpq   $4, %rax
    jl     .Lstep2_col_tail

    vmovupd (%r11,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)

    addq   $4, %rcx
    jmp    .Lstep2_col

.Lstep2_col_tail:
    cmpq   %rbx, %rcx
    jge    .Lstep2_row_next

    vmovsd (%r11,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd (%r13,%rcx,8), %xmm2
    vaddsd %xmm1, %xmm2, %xmm2
    vmovsd %xmm2, (%r13,%rcx,8)

    incq   %rcx
    jmp    .Lstep2_col_tail

.Lstep2_row_next:
    incq   %r8
    jmp    .Lstep2_row

    # ------------------------------------------------------------
    # Step 3: w += alpha * A * x
    # ------------------------------------------------------------
.Lstep3_outer:
    xorl   %r8d, %r8d              # row index i
.Lstep3_row:
    cmpq   %rbx, %r8
    jge    .Ldone

    movq   %r8, %rax
    imulq  %rbx, %rax
    leaq   (%r12,%rax,8), %r11     # row = A + i*n*8

    vxorpd %ymm0, %ymm0, %ymm0     # vector accumulator
    vxorpd %xmm3, %xmm3, %xmm3     # scalar tail accumulator
    xorl   %ecx, %ecx              # j = 0

.Lstep3_col:
    movq   %rbx, %rax
    subq   %rcx, %rax
    cmpq   $4, %rax
    jl     .Lstep3_col_tail

    vmovupd (%r11,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq   $4, %rcx
    jmp    .Lstep3_col

.Lstep3_col_tail:
    cmpq   %rbx, %rcx
    jge    .Lstep3_row_done

    vmovsd (%r11,%rcx,8), %xmm1
    vmovsd (%r13,%rcx,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3

    incq   %rcx
    jmp    .Lstep3_col_tail

.Lstep3_row_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd   %xmm1, %xmm0, %xmm0
    vhaddpd  %xmm0, %xmm0, %xmm0
    vaddsd   %xmm3, %xmm0, %xmm0

    vmulsd %xmm12, %xmm0, %xmm0    # alpha * dot
    vmovsd (%r15,%r8,8), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%r15,%r8,8)

    incq   %r8
    jmp    .Lstep3_row

.Ldone:
    vzeroupper
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret

    .size gemver, .-gemver
