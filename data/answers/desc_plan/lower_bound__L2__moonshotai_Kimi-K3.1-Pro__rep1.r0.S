    .text
    .globl  lower_bound
    .type   lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # sorted
    movq    %rdx, %rbx              # keys remaining
    movq    %rcx, %r14              # current keys pointer
    movq    %r8,  %r15              # current idx pointer

    cmpq    $4, %rbx
    jb      .Lscalar_tail

.Lvector_group:
    vmovdqu (%r14), %ymm0           # four keys
    vpxor   %ymm1, %ymm1, %ymm1     # four base offsets = 0
    movq    %r12, %rax              # shared len = n

    cmpq    $1, %rax
    jbe     .Lvector_final

.Lvector_search:
    movq    %rax, %rcx
    shrq    $1, %rcx                # half = floor(len / 2)

    leaq    -1(%rcx), %rdx          # half - 1
    vmovq   %rdx, %xmm5
    vpbroadcastq %xmm5, %ymm5
    vpaddq  %ymm5, %ymm1, %ymm2     # probe indices = base + half - 1

    vpcmpeqd %ymm6, %ymm6, %ymm6    # enable all gather lanes
    vpgatherqq %ymm6, (%r13,%ymm2,8), %ymm3

    # Signed comparison: key > sorted[probe], i.e. sorted[probe] < key.
    vpcmpgtq %ymm3, %ymm0, %ymm4

    vmovq   %rcx, %xmm5
    vpbroadcastq %xmm5, %ymm5       # broadcast half
    vpand   %ymm4, %ymm5, %ymm5     # half where the comparison is true
    vpaddq  %ymm5, %ymm1, %ymm1

    subq    %rcx, %rax              # len = ceil(old_len / 2)
    cmpq    $1, %rax
    ja      .Lvector_search

.Lvector_final:
    vpcmpeqd %ymm6, %ymm6, %ymm6
    vpgatherqq %ymm6, (%r13,%ymm1,8), %ymm3
    vpcmpgtq %ymm3, %ymm0, %ymm4

    # Each true mask lane is -1, so subtracting it increments that base.
    vpsubq  %ymm4, %ymm1, %ymm1
    vmovdqu %ymm1, (%r15)

    addq    $32, %r14
    addq    $32, %r15
    subq    $4, %rbx
    cmpq    $4, %rbx
    jae     .Lvector_group

.Lscalar_tail:
    testq   %rbx, %rbx
    je      .Ldone

.Lscalar_key:
    movq    (%r14), %rsi            # key
    xorl    %edi, %edi              # base = 0
    movq    %r12, %rax              # len = n

    cmpq    $1, %rax
    jbe     .Lscalar_final

.Lscalar_search:
    movq    %rax, %rcx
    shrq    $1, %rcx                # half

    leaq    (%rdi,%rcx), %rdx       # candidate base = base + half
    leaq    -1(%rdx), %r8           # probe = base + half - 1
    movq    (%r13,%r8,8), %r9

    cmpq    %rsi, %r9
    cmovlq  %rdx, %rdi              # advance only if value < key

    subq    %rcx, %rax
    cmpq    $1, %rax
    ja      .Lscalar_search

.Lscalar_final:
    movq    (%r13,%rdi,8), %r9
    xorl    %edx, %edx
    cmpq    %rsi, %r9
    setl    %dl                     # 1 exactly when value < key
    addq    %rdx, %rdi
    movq    %rdi, (%r15)

    addq    $8, %r14
    addq    $8, %r15
    decq    %rbx
    jnz     .Lscalar_key

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
