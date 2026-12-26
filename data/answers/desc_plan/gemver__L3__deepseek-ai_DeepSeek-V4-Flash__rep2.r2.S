.globl gemver
.type gemver, @function

.text

gemver:
    # Save callee-saved registers
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Save floating point arguments on stack
    subq  $32, %rsp
    movsd %xmm0, 0(%rsp)   # alpha
    movsd %xmm1, 8(%rsp)   # beta

    # Arguments:
    # rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
    # stack: rbp+16=w, rbp+24=x, rbp+32=y, rbp+40=z

    # Move to callee-saved registers
    movq  %rdi, %r12        # n
    movq  %rsi, %r13        # A
    movq  %rdx, %r14        # u1
    movq  %rcx, %r15        # v1
    movq  %r8,  -8(%rbp)    # u2
    movq  %r9,  -16(%rbp)   # v2

    # Phase 1: A += u1⊗v1 + u2⊗v2
    xorq  %rbx, %rbx        # i = 0
.L1_outer:
    cmpq  %r12, %rbx
    jge   .L1_done

    # load u1[i], u2[i]
    movsd (%r14,%rbx,8), %xmm2
    movq  -8(%rbp), %rax
    movsd (%rax,%rbx,8), %xmm3

    # row pointer = A + i*n*8
    movq  %rbx, %rax
    imulq %r12, %rax
    leaq  (%r13,%rax,8), %r10   # r10 = &A[i][0]

    # inner loop over j
    xorq  %r11, %r11            # j = 0
.L1_inner:
    cmpq  %r12, %r11
    jge   .L1_inner_done

    movsd (%r15,%r11,8), %xmm4   # v1[j]
    mulsd %xmm2, %xmm4           # u1[i]*v1[j]
    movq  -16(%rbp), %rax
    movsd (%rax,%r11,8), %xmm5   # v2[j]
    mulsd %xmm3, %xmm5
    addsd %xmm5, %xmm4
    addsd (%r10,%r11,8), %xmm4
    movsd %xmm4, (%r10,%r11,8)

    incq  %r11
    jmp   .L1_inner
.L1_inner_done:
    incq  %rbx
    jmp   .L1_outer
.L1_done:

    # Phase 2: x[j] += beta*(A^T*y)[j] + z[j]
    xorq  %rbx, %rbx            # j = 0
.L2_outer:
    cmpq  %r12, %rbx
    jge   .L2_done

    xorps %xmm5, %xmm5          # sum = 0
    xorq  %rcx, %rcx            # i = 0
.L2_inner:
    cmpq  %r12, %rcx
    jge   .L2_inner_done

    # offset = i*n + j
    movq  %rcx, %rax
    imulq %r12, %rax
    addq  %rbx, %rax
    movsd (%r13,%rax,8), %xmm6   # A[i][j]
    movq  32(%rbp), %rsi         # y
    movsd (%rsi,%rcx,8), %xmm7   # y[i]
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5

    incq  %rcx
    jmp   .L2_inner
.L2_inner_done:

    movsd 8(%rsp), %xmm0        # beta
    mulsd %xmm5, %xmm0
    movq  40(%rbp), %rsi        # z
    addsd (%rsi,%rbx,8), %xmm0
    movq  24(%rbp), %rsi        # x
    addsd (%rsi,%rbx,8), %xmm0
    movsd %xmm0, (%rsi,%rbx,8)

    incq  %rbx
    jmp   .L2_outer
.L2_done:

    # Phase 3: w[i] += alpha*(A*x)[i]  (x is updated now)
    xorq  %rbx, %rbx            # i = 0
.L3_outer:
    cmpq  %r12, %rbx
    jge   .L3_done

    # row pointer
    movq  %rbx, %rax
    imulq %r12, %rax
    leaq  (%r13,%rax,8), %r10   # r10 = &A[i][0]

    xorps %xmm5, %xmm5
    xorq  %rcx, %rcx            # j = 0
.L3_inner:
    cmpq  %r12, %rcx
    jge   .L3_inner_done

    movsd (%r10,%rcx,8), %xmm6  # A[i][j]
    movq  24(%rbp), %rsi        # x
    movsd (%rsi,%rcx,8), %xmm7  # x[j]
    mulsd %xmm7, %xmm6
    addsd %xmm6, %xmm5

    incq  %rcx
    jmp   .L3_inner
.L3_inner_done:

    movsd 0(%rsp), %xmm0        # alpha
    mulsd %xmm5, %xmm0
    movq  16(%rbp), %rsi        # w
    addsd (%rsi,%rbx,8), %xmm0
    movsd %xmm0, (%rsi,%rbx,8)

    incq  %rbx
    jmp   .L3_outer
.L3_done:

    # Restore
    addq  $32, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size gemver, .-gemver
