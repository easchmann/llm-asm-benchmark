.globl mvt
.type mvt, @function
mvt:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %rbx            # n
    movq %rsi, %r12            # x1
    movq %rdx, %r13            # x2
    movq %rcx, %r14            # y_1
    movq %r8, %r15             # y_2
    movq %r9, %rax             # A

    # ------------- Row loop for x1 -------------
    xorl %ecx, %ecx            # i = 0
.Lrow_outer:
    cmpq %rbx, %rcx
    jge .Lrow_done

    # r8 = row start = A + i*n
    movq %rax, %r8
    imulq %rbx, %r8
    leaq (%rax,%r8,8), %r8     # A + i*n*8 (row pointer)

    vxorpd %ymm0, %ymm0, %ymm0 # accumulator = 0

    # inner loop j = 0
    xorl %r9d, %r9d
.Lrow_inner:
    movq %rbx, %r10
    subq %r9, %r10
    cmpq $4, %r10
    jl .Lrow_tail

    # vector: load 4 A elements, 4 y_1
    vmovupd (%r8,%r9,8), %ymm1
    vmovupd (%r14,%r9,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r9
    jmp .Lrow_inner

.Lrow_tail:
    # scalar tail
    cmpq %rbx, %r9
    jge .Lrow_reduce
    movq (%r8,%r9,8), %xmm1
    movq (%r14,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    jmp .Lrow_tail

.Lrow_reduce:
    # horizontal add ymm0 -> scalar sum in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # add to x1[i]
    movsd (%r12,%rcx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r12,%rcx,8)

    incq %rcx
    jmp .Lrow_outer
.Lrow_done:

    # ------------- Column loop for x2 -------------
    xorl %ecx, %ecx            # i = 0 (column index)
.Lcol_outer:
    cmpq %rbx, %rcx
    jge .Lcol_done

    vxorpd %ymm0, %ymm0, %ymm0 # accumulator

    # r8 = column pointer = A + i*8
    movq %rax, %r8
    leaq (%r8,%rcx,8), %r8

    # inner loop j = 0
    xorl %r9d, %r9d
.Lcol_inner:
    movq %rbx, %r10
    subq %r9, %r10
    cmpq $4, %r10
    jl .Lcol_tail

    # load 4 A[i + j*n], 4 y_2[j]
    movq %r9, %r11
    imulq %rbx, %r11          # j*n
    leaq (%r8,%r11,8), %rdx   # A + (j*n + i)*8
    vmovupd (%rdx), %ymm1
    vmovupd (%r15,%r9,8), %ymm2
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0

    addq $4, %r9
    jmp .Lcol_inner

.Lcol_tail:
    cmpq %rbx, %r9
    jge .Lcol_reduce
    movq %r9, %r11
    imulq %rbx, %r11
    leaq (%r8,%r11,8), %rdx
    movsd (%rdx), %xmm1
    movsd (%r15,%r9,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    incq %r9
    jmp .Lcol_tail

.Lcol_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    # add to x2[i]
    movsd (%r13,%rcx,8), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    movsd %xmm1, (%r13,%rcx,8)

    incq %rcx
    jmp .Lcol_outer
.Lcol_done:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret
.size mvt, .-mvt
