    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

    # Number of complete four-key blocks.
    movq    %rdx, %r9
    shrq    $2, %r9
    testq   %r9, %r9
    jz      .Ltail_setup

    # ymm9 = {1, 1, 1, 1}
    movl    $1, %eax
    vmovq   %rax, %xmm9
    vpbroadcastq %xmm9, %ymm9

    .p2align 4
.Lvector_block:
    # ymm0 = four keys, ymm1 = lo = 0, ymm2 = hi = n.
    vmovdqu (%rcx), %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vmovq   %rdi, %xmm2
    vpbroadcastq %xmm2, %ymm2

    # n >= 1, so initially every lane is active.
    vpcmpeqq %ymm3, %ymm3, %ymm3

    .p2align 4
.Lvector_search:
    # ymm4 = mid = lo + ((hi - lo) >> 1).
    vpsubq  %ymm1, %ymm2, %ymm4
    vpsrlq  $1, %ymm4, %ymm4
    vpaddq  %ymm1, %ymm4, %ymm4

    # Gather sorted[mid] only for active lanes.  The gather destroys
    # its mask operand, so preserve the active mask in ymm3.
    vmovdqa %ymm3, %ymm5
    vpgatherqq %ymm5, (%rsi,%ymm4,8), %ymm6

    # ymm7 = active & (key > sorted[mid]), i.e. sorted[mid] < key.
    vpcmpgtq %ymm6, %ymm0, %ymm7
    vpand   %ymm3, %ymm7, %ymm7

    # The complementary active lanes satisfy sorted[mid] >= key.
    vpxor   %ymm7, %ymm3, %ymm8

    # Right-moving lanes set lo = mid + 1.
    vpaddq  %ymm9, %ymm4, %ymm10
    vpblendvb %ymm7, %ymm10, %ymm1, %ymm1

    # The other active lanes set hi = mid; completed lanes stay unchanged.
    vpblendvb %ymm8, %ymm4, %ymm2, %ymm2

    # Continue while any lane still has hi > lo.
    vpcmpgtq %ymm1, %ymm2, %ymm3
    vptest  %ymm3, %ymm3
    jnz     .Lvector_search

    # All answers are now in lo.
    vmovdqu %ymm1, (%r8)
    addq    $32, %rcx
    addq    $32, %r8
    decq    %r9
    jnz     .Lvector_block

.Ltail_setup:
    # Process q mod 4 keys with scalar searches.
    movq    %rdx, %r9
    andq    $3, %r9
    jz      .Ldone

    .p2align 4
.Lscalar_key:
    movq    (%rcx), %rdx       # current key
    xorl    %eax, %eax         # lo = 0
    movq    %rdi, %r10         # hi = n

.Lscalar_search:
    cmpq    %r10, %rax
    je      .Lscalar_store

    # mid = lo + ((hi - lo) >> 1)
    movq    %r10, %r11
    subq    %rax, %r11
    shrq    $1, %r11
    addq    %rax, %r11

    # Signed comparison of sorted[mid] with the key.
    cmpq    %rdx, (%rsi,%r11,8)
    jge     .Lscalar_move_hi

    leaq    1(%r11), %rax      # sorted[mid] < key: lo = mid + 1
    jmp     .Lscalar_search

.Lscalar_move_hi:
    movq    %r11, %r10         # sorted[mid] >= key: hi = mid
    jmp     .Lscalar_search

.Lscalar_store:
    movq    %rax, (%r8)
    addq    $8, %rcx
    addq    $8, %r8
    decq    %r9
    jnz     .Lscalar_key

.Ldone:
    vzeroupper
    ret
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
