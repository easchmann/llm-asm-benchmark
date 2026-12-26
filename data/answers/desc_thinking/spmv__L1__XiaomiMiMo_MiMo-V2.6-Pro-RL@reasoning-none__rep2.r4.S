    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    64(%rsp), %rbp         # y

    testq   %rdi, %rdi
    jle     .Lend

    xorl    %r10d, %r10d           # i = 0

.Lrow:
    movq    (%rdx, %r10, 8), %r11          # k_start
    movq    8(%rdx, %r10, 8), %r12         # k_end

    movq    %r12, %r13
    subq    %r11, %r13                     # nnz
    jle     .Lstore_zero

    # Use two separate accumulators: ymm for vector, xmm for leftover
    vxorpd  %ymm0, %ymm0, %ymm0           # vec acc (4 lanes)
    xorpd   %xmm1, %xmm1                   # scalar acc

    movq    %r11, %rax                     # k

.Livec:
    cmpq    $4, %r13
    jl      .Lscalar

    # build index vector as 4 x int64
    vmovq   (%rcx, %rax, 8), %xmm2
    vpinsrq $1, 8(%rcx, %rax, 8), %xmm2, %xmm2
    vmovq   16(%rcx, %rax, 8), %xmm3
    vpinsrq $1, 24(%rcx, %rax, 8), %xmm3, %xmm3
    vinserti128 $1, %xmm3, %ymm2, %ymm2

    vpcmpeqd %ymm9, %ymm9, %ymm9
    vxorpd  %ymm8, %ymm8, %ymm8
    vgatherqpd %ymm8, (%r9, %ymm2, 8), %ymm9

    vmovupd  (%r8, %rax, 8), %ymm10
    vfmadd231pd %ymm8, %ymm10, %ymm0

    addq    $4, %rax
    subq    $4, %r13
    jmp     .Livec

.Lscalar:
    # Accumulate remaining elements into xmm1 (separate from vec acc)
    testq   %r13, %r13
    jle     .Lreduce

.Lsc_loop:
    movsd   (%r8, %rax, 8), %xmm2
    movq    (%rcx, %rax, 8), %r12
    mulsd   (%r9, %r12, 8), %xmm2
    addsd   %xmm2, %xmm1
    incq    %rax
    decq    %r13
    jg      .Lsc_loop

.Lreduce:
    # horizontal sum of ymm0 -> add to xmm1
    vextractf128 $1, %ymm0, %xmm3
    vaddpd  %xmm3, %xmm0, %xmm3
    vmovhlps %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp, %r10, 8)
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow
    jmp     .Lend

.Lstore_zero:
    xorpd   %xmm1, %xmm1
    vmovsd  %xmm1, (%rbp, %r10, 8)
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow

.Lend:
    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size spmv, .-spmv
