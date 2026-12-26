.text
.globl lower_bound
.type lower_bound, @function

lower_bound:
    testq   %rdx, %rdx
    jz      .Ldone

.Lkey_loop:
    movq    (%rcx), %r10            # r10 = key
    addq    $8, %rcx

    testq   %rdi, %rdi
    jz      .Ln_empty

    movq    (%rsi), %r11
    cmpq    %r11, %r10
    jle     .Lemit_zero

    movq    -8(%rsi,%rdi,8), %r11
    cmpq    %r11, %r10
    jg      .Lemit_n

    # binary search lo=0, hi=n-1
    xorq    %rax, %rax
    movq    %rdi, %r9
    decq    %r9

.Lmid_loop:
    leaq    1(%rax,%r9), %r11
    shrq    $1, %r11            # mid
    cmpq    %r10, (%rsi,%r11,8) # sorted[mid] - key
    jl      .Lgo_hi             # sorted[mid] < key -> lo = mid
    movq    %r11, %r9           # sorted[mid] >= key -> hi = mid
    jmp     .Lcheck
.Lgo_hi:
    movq    %r11, %rax
.Lcheck:
    movq    %r9, %r11
    subq    %rax, %r11
    cmpq    $1, %r11
    jg      .Lmid_loop

    # answer = hi
    movq    %r9, (%r8)
    jmp     .Lemit_next

.Lemit_zero:
    movq    $0, (%r8)
    jmp     .Lemit_next

.Lemit_n:
    movq    %rdi, (%r8)
    jmp     .Lemit_next

.Ln_empty:
    movq    $0, (%r8)

.Lemit_next:
    addq    $8, %r8
    decq    %rdx
    jnz     .Lkey_loop

.Ldone:
    ret

.size lower_bound, .-lower_bound
