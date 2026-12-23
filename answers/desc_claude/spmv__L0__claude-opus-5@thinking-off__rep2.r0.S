    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    16(%rbp), %r10          # y
    testq   %rdi, %rdi
    jle     .Ldone

    # register plan:
    #  rdi = nrows
    #  rdx = rowptr
    #  rcx = col
    #  r8  = val
    #  r9  = x
    #  r10 = y
    #  r11 = i
    #  rbx = k (current index)
    #  r12 = end index for row
    xorq    %r11, %r11
    movq    (%rdx), %rbx            # k = rowptr[0]

.Lrow_loop:
    movq    8(%rdx,%r11,8), %r12    # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %ymm1, %ymm1, %ymm1

    movq    %r12, %r13
    subq    %rbx, %r13              # len = end - k
    jle     .Lstore                 # empty (or malformed) row

    cmpq    $4, %r13
    jl      .Ltail

    # vector part: process floor(len/4)*4 elements
    movq    %r13, %r14
    andq    $-4, %r14
    addq    %rbx, %r14              # vend = k + (len & ~3)

.Lvec_loop:
    vmovdqu (%rcx,%rbx,8), %ymm2        # 4 column indices (64-bit)
    vmovupd (%r8,%rbx,8), %ymm3         # 4 values
    vpcmpeqd %ymm4, %ymm4, %ymm4        # all-ones mask
    vgatherqpd %ymm4, (%r9,%ymm2,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $4, %rbx
    cmpq    %r14, %rbx
    jb      .Lvec_loop

.Ltail:
    cmpq    %r12, %rbx
    jae     .Lreduce
.Ltail_loop:
    movq    (%rcx,%rbx,8), %r13         # col[k]
    vmovsd  (%r8,%rbx,8), %xmm2         # val[k]
    vmulsd  (%r9,%r13,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %rbx
    cmpq    %r12, %rbx
    jb      .Ltail_loop

.Lreduce:
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)
    movq    %r12, %rbx                  # k = end (start of next row)
    addq    $1, %r11
    cmpq    %rdi, %r11
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
