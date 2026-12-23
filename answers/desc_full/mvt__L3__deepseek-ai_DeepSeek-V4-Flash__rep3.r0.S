.text
.globl mvt
.type mvt, @function

mvt:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    movq  %rdi, %r12          # n
    movq  %rsi, %r13          # x1
    movq  %rdx, %r14          # x2
    movq  %rcx, %r15          # y_1
    movq  %r8,  %rbx          # y_2
    movq  %r9,  %r10          # A

    # t1 = A * y_1, add to x1
    xorl  %r11d, %r11d        # i = 0
.Lloop_i:
    cmpq  %r12, %r11
    jge   .Ldone_i
    vxorpd %ymm0, %ymm0, %ymm0  # sum = 0 (4 doubles per reg)
    xorl  %eax, %eax          # j = 0
.Lloop_j:
    cmpq  %r12, %rax
    jge   .Lfinish_row1
    vmovupd (%r10,%rax,8), %ymm1       # A[i*n + j]..+3
    vmovupd (%r15,%rax,8), %ymm2       # y_1[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq  $4, %rax
    cmpq  %r12, %rax
    jl    .Lloop_j
.Lfinish_row1:
    # Reduce 4-lane sum
    vperm2f128 $1, %ymm0, %ymm0, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vpermilpd $1, %ymm0, %ymm3
    vaddsd %xmm3, %xmm0, %xmm0
    # add to x1[i]
    movsd  (%r13,%r11,8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r13,%r11,8)

    # t2 = A^T * y_2, add to x2
    vxorpd %ymm0, %ymm0, %ymm0
    xorl  %eax, %eax
.Lloop_j2:
    cmpq  %r12, %rax
    jge   .Lfinish_row2
    # For transpose, element (j,i) is A[j*n + i]
    movq  %rax, %rcx
    imulq %r12, %rcx          # j*n
    addq  %r11, %rcx          # + i
    vmovupd (%r10,%rcx,8), %ymm1
    vmovupd (%rbx,%rax,8), %ymm2   # y_2[j..j+3]
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq  $4, %rax
    cmpq  %r12, %rax
    jl    .Lloop_j2
.Lfinish_row2:
    vperm2f128 $1, %ymm0, %ymm0, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vpermilpd $1, %ymm0, %ymm3
    vaddsd %xmm3, %xmm0, %xmm0
    movsd  (%r14,%r11,8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r14,%r11,8)

    incq  %r11
    jmp   .Lloop_i
.Ldone_i:

    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
.size mvt, .-mvt
