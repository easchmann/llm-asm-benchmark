    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # n
    movq    %rsi, %r12          # sorted
    movq    %rdx, %r13          # keys remaining
    movq    %rcx, %r14          # current keys pointer
    movq    %r8,  %r15          # current idx pointer

    cmpq    $4, %r13
    jl      .Ltail_test

    # YMM0 = {n,n,n,n}, YMM9 = {1,1,1,1}.
    vmovq   %rbx, %xmm0
    vpbroadcastq %xmm0, %ymm0
    movl    $1, %eax
    vmovq   %rax, %xmm9
    vpbroadcastq %xmm9, %ymm9

.Lvector_group:
    vmovdqu (%r14), %ymm1       # four keys
    vpxor   %ymm2, %ymm2, %ymm2 # lo = 0
    vmovdqa %ymm0, %ymm3        # hi = n

.Lvector_search:
    # YMM5 = active lanes: hi > lo.
    vpcmpgtq %ymm2, %ymm3, %ymm5
    vptest  %ymm5, %ymm5
    jz      .Lvector_store

    # mid = lo + ((hi - lo) >> 1), including harmless values
    # for inactive lanes.
    vpsubq  %ymm2, %ymm3, %ymm4
    vpsrlq  $1, %ymm4, %ymm4
    vpaddq  %ymm2, %ymm4, %ymm4

    # Gather sorted[mid] only for active lanes.  The gather destroys
    # its mask operand, so use a copy of the active mask.
    vmovdqa %ymm5, %ymm7
    vpgatherqq %ymm7, (%r12,%ymm4,8), %ymm6

    # YMM7 = active lanes for which sorted[mid] < key.
    vpcmpgtq %ymm6, %ymm1, %ymm7
    vpand   %ymm5, %ymm7, %ymm7

    # YMM8 = active lanes for which hi must move to mid.
    # Since YMM7 is a subset of YMM5, XOR gives active & ~right_mask.
    vpxor   %ymm7, %ymm5, %ymm8

    # lo = right_mask ? mid + 1 : lo.
    vpaddq  %ymm9, %ymm4, %ymm10
    vpxor   %ymm2, %ymm10, %ymm10
    vpand   %ymm7, %ymm10, %ymm10
    vpxor   %ymm10, %ymm2, %ymm2

    # hi = left_mask ? mid : hi.
    vpxor   %ymm3, %ymm4, %ymm10
    vpand   %ymm8, %ymm10, %ymm10
    vpxor   %ymm10, %ymm3, %ymm3

    jmp     .Lvector_search

.Lvector_store:
    vmovdqu %ymm2, (%r15)
    addq    $32, %r14
    addq    $32, %r15
    subq    $4, %r13
    cmpq    $4, %r13
    jge     .Lvector_group

.Ltail_test:
    testq   %r13, %r13
    jz      .Lreturn

.Lscalar_key:
    movq    (%r14), %rax        # key
    xorl    %ecx, %ecx          # lo = 0
    movq    %rbx, %rdx          # hi = n

.Lscalar_search:
    cmpq    %rdx, %rcx
    jge     .Lscalar_store

    movq    %rdx, %rsi
    subq    %rcx, %rsi
    shrq    $1, %rsi
    addq    %rcx, %rsi          # mid

    movq    (%r12,%rsi,8), %rdi
    cmpq    %rax, %rdi
    jl      .Lscalar_move_lo

    movq    %rsi, %rdx          # hi = mid
    jmp     .Lscalar_search

.Lscalar_move_lo:
    leaq    1(%rsi), %rcx       # lo = mid + 1
    jmp     .Lscalar_search

.Lscalar_store:
    movq    %rcx, (%r15)
    addq    $8, %r14
    addq    $8, %r15
    decq    %r13
    jnz     .Lscalar_key

.Lreturn:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
