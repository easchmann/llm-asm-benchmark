.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    pushq   %rbx

    # R10 = q rounded down to a multiple of four; R9 = t.
    movq    %rdx, %r10
    andq    $-4, %r10
    xorl    %r9d, %r9d

    # YMM11 = { n, n, n, n }.
    vmovq   %rdi, %xmm0
    vpbroadcastq %xmm0, %ymm11

    # YMM10 = { 1, 1, 1, 1 }.
    movl    $1, %eax
    vmovq   %rax, %xmm0
    vpbroadcastq %xmm0, %ymm10

.Lvector_group_test:
    cmpq    %r10, %r9
    jge     .Lvector_done

    # Load four keys and initialize lo = 0, hi = n.
    vmovdqu (%rcx,%r9,8), %ymm2
    vpxor   %ymm0, %ymm0, %ymm0
    vmovdqa %ymm11, %ymm1

    # Initially every lane is active because n >= 1.
    vpcmpeqq %ymm5, %ymm5, %ymm5

.Lvector_search:
    # YMM3 = mid = lo + ((hi - lo) >> 1).
    vpsubq  %ymm0, %ymm1, %ymm4
    vpsrlq  $1, %ymm4, %ymm4
    vpaddq  %ymm4, %ymm0, %ymm3

    # Gather sorted[mid] for active lanes only.  The gather destroys
    # its mask operand, so use a disposable copy in YMM8.
    vpxor   %ymm7, %ymm7, %ymm7
    vmovdqa %ymm5, %ymm8
    vpgatherqq %ymm8, (%rsi,%ymm3,8), %ymm7

    # YMM6 = active && (key > sorted[mid]), i.e. sorted[mid] < key.
    vpcmpgtq %ymm7, %ymm2, %ymm6
    vpand   %ymm5, %ymm6, %ymm6

    # YMM4 = mid + 1.
    vpaddq  %ymm10, %ymm3, %ymm4

    # lo ^= (lo ^ (mid + 1)) & YMM6.
    vpxor   %ymm0, %ymm4, %ymm4
    vpand   %ymm6, %ymm4, %ymm4
    vpxor   %ymm4, %ymm0, %ymm0

    # YMM9 selects active lanes taking the hi = mid branch.  Since
    # YMM6 is a subset of the active mask, XOR gives active & ~YMM6.
    vpxor   %ymm6, %ymm5, %ymm9

    # hi ^= (hi ^ mid) & YMM9.
    vpxor   %ymm1, %ymm3, %ymm4
    vpand   %ymm9, %ymm4, %ymm4
    vpxor   %ymm4, %ymm1, %ymm1

    # Continue if any lane still has hi > lo.
    vpcmpgtq %ymm0, %ymm1, %ymm5
    vptest  %ymm5, %ymm5
    jne     .Lvector_search

    vmovdqu %ymm0, (%r8,%r9,8)
    addq    $4, %r9
    jmp     .Lvector_group_test

.Lvector_done:
    # R9 now equals q rounded down to a multiple of four.

.Lscalar_test:
    cmpq    %rdx, %r9
    jge     .Ldone

    # RBX = key, RAX = lo, R11 = hi.
    movq    (%rcx,%r9,8), %rbx
    xorl    %eax, %eax
    movq    %rdi, %r11

.Lscalar_search:
    cmpq    %r11, %rax
    jge     .Lscalar_store

    # R10 = mid = lo + ((hi - lo) >> 1).
    movq    %r11, %r10
    subq    %rax, %r10
    shrq    $1, %r10
    addq    %rax, %r10

    # Signed comparison: if key > sorted[mid], take lo = mid + 1.
    cmpq    (%rsi,%r10,8), %rbx
    jg      .Lscalar_set_lo

    movq    %r10, %r11
    jmp     .Lscalar_search

.Lscalar_set_lo:
    leaq    1(%r10), %rax
    jmp     .Lscalar_search

.Lscalar_store:
    movq    %rax, (%r8,%r9,8)
    incq    %r9
    jmp     .Lscalar_test

.Ldone:
    vzeroupper
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
.section .note.GNU-stack,"",@progbits
