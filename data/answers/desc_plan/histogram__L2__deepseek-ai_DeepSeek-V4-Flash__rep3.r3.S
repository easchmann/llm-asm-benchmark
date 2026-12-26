    .text
    .globl histogram
    .type histogram, @function

histogram:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rsi, %r12              # data
    movq    %rcx, %r13              # hist

    cmpq    $4, %rdi
    jl      .Lscalar_tail

    movq    %rdi, %r15
    shrq    $2, %r15                # vector iterations

    # ones vector
    vpcmpeqd %ymm0, %ymm0, %ymm0
    vpsllq   $63, %ymm0, %ymm0
    vpsrlq   $63, %ymm0, %ymm0      # ymm0 = [1,1,1,1]

    # mask
    movl    $0x0F, %eax
    vmovq   %rax, %xmm1
    vpbroadcastq %xmm1, %ymm1

    xorl    %r14d, %r14d            # loop counter

.Lvector_loop:
    vmovdqu  (%r12), %ymm2          # indices
    vpgatherqq %ymm1, (%r13,%ymm2,8), %ymm3
    vpaddq   %ymm0, %ymm3, %ymm3

    # extract 4 counts and store
    # use xmm2 and xmm3 with pextrq
    vextracti128 $1, %ymm2, %xmm4   # indices high
    vextracti128 $1, %ymm3, %xmm5   # counts high

    # low 2
    vmovq    %xmm2, %rax
    vpextrq  $1, %xmm2, %rbx
    vmovq    %xmm3, %r8
    vpextrq  $1, %xmm3, %r9

    movq     %r8, (%r13,%rax,8)
    movq     %r9, (%r13,%rbx,8)

    # high 2
    vmovq    %xmm4, %rax
    vpextrq  $1, %xmm4, %rbx
    vmovq    %xmm5, %r8
    vpextrq  $1, %xmm5, %r9

    movq     %r8, (%r13,%rax,8)
    movq     %r9, (%r13,%rbx,8)

    addq     $32, %r12
    incq     %r14
    cmpq     %r15, %r14
    jl       .Lvector_loop

.Lscalar_tail:
    movl    %edi, %r9d
    andl    $3, %r9d
    jz      .Ldone

.Lscalar_loop:
    movq    (%r12), %rax
    movq    (%r13,%rax,8), %rbx
    incq    %rbx
    movq    %rbx, (%r13,%rax,8)
    addq    $8, %r12
    decl    %r9d
    jnz     .Lscalar_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size histogram, .-histogram
