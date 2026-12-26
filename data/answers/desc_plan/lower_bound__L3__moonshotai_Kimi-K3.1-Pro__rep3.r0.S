    .text
    .p2align 4
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # RDI = n, RSI = sorted, RDX = keys remaining
    # RCX = current keys, R8 = current idx

    cmpq    $4, %rdx
    jb      .Lscalar_keys

    # Vector constants: zero, one, and four copies of n.
    vpxor       %ymm3, %ymm3, %ymm3
    vpcmpeqq    %ymm4, %ymm4, %ymm4
    vpsrlq      $63, %ymm4, %ymm4
    vmovq       %rdi, %xmm5
    vpbroadcastq %xmm5, %ymm5

    # T = floor(log2(n)) + 1; n is known to be nonzero.
    bsrq    %rdi, %r9
    incq    %r9

.Lvector_group:
    vmovdqu (%rcx), %ymm0           # Four keys.
    vmovdqa %ymm3, %ymm1            # first = 0
    vmovdqa %ymm5, %ymm2            # count = n
    movq    %r9, %rax

.Lvector_iteration:
    # active = (count > 0), using signed qword comparison.
    vpcmpgtq %ymm3, %ymm2, %ymm6

    # step = count >> 1; mid = first + step.
    vpsrlq  $1, %ymm2, %ymm7
    vpaddq  %ymm7, %ymm1, %ymm8

    # Gather sorted[mid] only for active lanes.  The gather destroys
    # its mask register, so retain the active mask in YMM6.
    vpxor       %ymm9, %ymm9, %ymm9
    vmovdqa     %ymm6, %ymm11
    vpgatherqq  %ymm11, (%rsi,%ymm8,8), %ymm9

    # predicate = active && (key > sorted[mid]), i.e. sorted[mid] < key.
    vpcmpgtq %ymm9, %ymm0, %ymm10
    vpand    %ymm6, %ymm10, %ymm10

    # Candidates for the right-side update.
    vpaddq  %ymm4, %ymm8, %ymm12       # mid + 1
    vpsubq  %ymm7, %ymm2, %ymm13
    vpsubq  %ymm4, %ymm13, %ymm13      # count - step - 1

    # first = predicate ? mid + 1 : first.
    # Inactive lanes have a false predicate and therefore stay unchanged.
    vpand   %ymm10, %ymm12, %ymm14
    vpandn  %ymm1, %ymm10, %ymm15
    vpor    %ymm15, %ymm14, %ymm1

    # count = predicate ? count - step - 1 : step.
    # For an inactive lane, step is zero, so count remains zero.
    vpand   %ymm10, %ymm13, %ymm14
    vpandn  %ymm7, %ymm10, %ymm15
    vpor    %ymm15, %ymm14, %ymm2

    decq    %rax
    jnz     .Lvector_iteration

    vmovdqu %ymm1, (%r8)
    addq    $32, %rcx
    addq    $32, %r8
    subq    $4, %rdx
    cmpq    $4, %rdx
    jae     .Lvector_group

.Lscalar_keys:
    testq   %rdx, %rdx
    jz      .Ldone

.Lscalar_loop:
    movq    (%rcx), %r11             # key
    xorl    %r9d, %r9d               # first = 0
    movq    %rdi, %r10               # count = n

.Lscalar_test:
    testq   %r10, %r10
    jz      .Lscalar_store

    # RAX first holds step, then mid = first + step.
    movq    %r10, %rax
    shrq    $1, %rax
    addq    %r9, %rax

    # Take the right branch exactly when sorted[mid] < key.
    cmpq    (%rsi,%rax,8), %r11
    jg      .Lscalar_right

    # Left branch: first is unchanged and count = step = mid - first.
    subq    %r9, %rax
    movq    %rax, %r10
    jmp     .Lscalar_test

.Lscalar_right:
    # new_first = mid + 1
    # new_count = old_first + old_count - new_first
    addq    %r9, %r10
    leaq    1(%rax), %rax
    subq    %rax, %r10
    movq    %rax, %r9
    jmp     .Lscalar_test

.Lscalar_store:
    movq    %r9, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %rdx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size lower_bound, .-lower_bound
    .section .note.GNU-stack,"",@progbits
