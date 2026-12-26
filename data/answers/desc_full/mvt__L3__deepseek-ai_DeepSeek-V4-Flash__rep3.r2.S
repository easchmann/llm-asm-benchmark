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

    xorl  %r11d, %r11d        # i = 0
.Lloop_i:
    cmpq  %r12, %r11
    jge   .Ldone_i

    # Row offset for A row i: i*n*8 bytes
    movq  %r11, %rax
    imulq %r12, %rax          # i*n
    shlq  $3, %rax            # *8
    movq  %rax, %r9           # row_offset_i

    # --- x1[i] += sum_j A[i][j] * y1[j] ---
    vxorpd %ymm0, %ymm0, %ymm0
    xorl  %eax, %eax          # j = 0
.Lloop_j1:
    cmpq  %r12, %rax
    jge   .Lend_j1
    leaq  (%r10,%rax,8), %rcx
    addq  %r9, %rcx          # A + (i*n + j)*8
    vmovupd (%rcx), %ymm1
    vmovupd (%r15,%rax,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq  $4, %rax
    cmpq  %r12, %rax
    jl    .Lloop_j1
.Lend_j1:
    # horizontal sum of ymm0
    vperm2f128 $1, %ymm0, %ymm0, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0
    vpermilpd $1, %ymm0, %ymm3
    vaddsd %xmm3, %xmm0, %xmm0
    movsd  (%r13,%r11,8), %xmm1
    addsd  %xmm0, %xmm1
    movsd  %xmm1, (%r13,%r11,8)

    # --- x2[i] += sum_j A[j][i] * y2[j] ---
    vxorpd %ymm0, %ymm0, %ymm0
    xorl  %eax, %eax          # j = 0
.Lloop_j2:
    cmpq  %r12, %rax
    jge   .Lend_j2
    # column i of A: A[j*n + i]
    movq  %rax, %rcx
    imulq %r12, %rcx          # j*n
    shlq  $3, %rcx            # *8
    leaq  (%r10,%r11,8), %rdx # base + i*8
    addq  %rcx, %rdx          # A + (j*n + i)*8
    vmovupd (%rdx), %ymm1
    vmovupd (%rbx,%rax,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq  $4, %rax
    cmpq  %r12, %rax
    jl    .Lloop_j2
.Lend_j2:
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
