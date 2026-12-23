    .text
    .globl  spmv
    .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
#  rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
#  r8  = val     r9  = x       8(%rsp) = y

spmv:
    movq    8(%rsp), %r10           # y
    pushq   %rbx
    pushq   %r12

    testq   %rdi, %rdi
    jle     .Ldone
    xorl    %eax, %eax              # i = 0

.Lrow:
    movq    (%rdx,%rax,8), %r12     # k0 = rowptr[i]
    movq    8(%rdx,%rax,8), %rbx    # rowptr[i+1]
    subq    %r12, %rbx              # len = rowptr[i+1] - rowptr[i]
    leaq    (%rcx,%r12,8), %rsi     # &col[k0]
    leaq    (%r8,%r12,8), %r11      # &val[k0]

    vxorpd  %xmm0, %xmm0, %xmm0     # acc0 = 0 (zeroes all of ymm0)
    cmpq    $4, %rbx
    jl      .Lscalar                # short row: scalar only

    vxorpd  %xmm1, %xmm1, %xmm1     # acc1 = 0
    cmpq    $8, %rbx
    jl      .Lv4

    .p2align 4
.Lv8:                               # 8 nonzeros per iteration
    vpcmpeqd %ymm7, %ymm7, %ymm7    # gather mask = all ones
    vmovdqu (%rsi), %ymm2           # col[k..k+3]
    vgatherqpd %ymm7, (%r9,%ymm2,8), %ymm4
    vpcmpeqd %ymm7, %ymm7, %ymm7
    vmovdqu 32(%rsi), %ymm3         # col[k+4..k+7]
    vgatherqpd %ymm7, (%r9,%ymm3,8), %ymm5
    vmulpd  (%r11), %ymm4, %ymm4    # * val[k..k+3]
    vmulpd  32(%r11), %ymm5, %ymm5  # * val[k+4..k+7]
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    addq    $64, %rsi
    addq    $64, %r11
    subq    $8, %rbx
    cmpq    $8, %rbx
    jge     .Lv8

    cmpq    $4, %rbx
    jl      .Lhsum

.Lv4:                               # one 4-wide block
    vpcmpeqd %ymm7, %ymm7, %ymm7
    vmovdqu (%rsi), %ymm2
    vgatherqpd %ymm7, (%r9,%ymm2,8), %ymm4
    vmulpd  (%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %r11
    subq    $4, %rbx

.Lhsum:                             # horizontal reduction into xmm0
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar:
    testq   %rbx, %rbx
    jle     .Lstore
    .p2align 4
.Lsloop:
    movq    (%rsi), %r12            # j = col[k]
    vmovsd  (%r9,%r12,8), %xmm2     # x[j]
    vmulsd  (%r11), %xmm2, %xmm2    # * val[k]
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %r11
    decq    %rbx
    jnz     .Lsloop

.Lstore:
    vmovsd  %xmm0, (%r10,%rax,8)    # y[i] = sum
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
