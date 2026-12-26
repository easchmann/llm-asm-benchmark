    .text
    .p2align 4
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
    # Clear hist four elements (32 bytes) at a time.
    movq    %rcx, %r10              # current output pointer
    movq    %rdx, %r11              # elements left to clear
    vpxor   %ymm0, %ymm0, %ymm0

    cmpq    $4, %r11
    jb      .Lclear_tail

    .p2align 4
.Lclear_vector:
    vmovdqu %ymm0, (%r10)
    addq    $32, %r10
    subq    $4, %r11
    cmpq    $4, %r11
    jae     .Lclear_vector

.Lclear_tail:
    testq   %r11, %r11
    je      .Lclear_done

    .p2align 4
.Lclear_scalar:
    movq    $0, (%r10)
    addq    $8, %r10
    decq    %r11
    jne     .Lclear_scalar

.Lclear_done:
    # Count four elements per iteration. Incrementing memory directly
    # preserves correctness even when several values are identical.
    cmpq    $4, %rdi
    jb      .Lcount_tail

    .p2align 4
.Lcount_unrolled:
    movq    0(%rsi), %rax
    incq    (%rcx,%rax,8)
    movq    8(%rsi), %rax
    incq    (%rcx,%rax,8)
    movq    16(%rsi), %rax
    incq    (%rcx,%rax,8)
    movq    24(%rsi), %rax
    incq    (%rcx,%rax,8)

    addq    $32, %rsi
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lcount_unrolled

.Lcount_tail:
    testq   %rdi, %rdi
    je      .Ldone

    .p2align 4
.Lcount_scalar:
    movq    (%rsi), %rax
    incq    (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %rdi
    jne     .Lcount_scalar

.Ldone:
    vzeroupper
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
