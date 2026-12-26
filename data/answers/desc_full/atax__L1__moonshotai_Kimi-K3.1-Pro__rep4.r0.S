    .text
    .globl atax
    .type atax, @function
atax:
    # rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

    # Set all n elements of y to zero.
    movq    %rsi, %rax
    movq    %r8, %r10
    xorpd   %xmm0, %xmm0
.Lzero_y:
    movsd   %xmm0, (%r10)
    addq    $8, %r10
    decq    %rax
    jnz     .Lzero_y

.Lrow_loop:
    # Compute tmp[i] = sum_j A[i][j] * x[j].
    xorpd   %xmm0, %xmm0          # accumulator
    movq    %rdx, %r10            # current A element
    movq    %rcx, %r11            # current x element
    movq    %rsi, %rax            # column countdown

.Ldot_loop:
    movsd   (%r10), %xmm1
    mulsd   (%r11), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Ldot_loop

    movsd   %xmm0, (%r9)          # tmp[i]

    # y[j] += A[i][j] * tmp[i] for every column.
    movq    %rdx, %r10            # restart at beginning of A row
    movq    %r8, %r11             # current y element
    movq    %rsi, %rax

.Lupdate_loop:
    movsd   (%r10), %xmm1
    mulsd   %xmm0, %xmm1
    addsd   (%r11), %xmm1
    movsd   %xmm1, (%r11)
    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lupdate_loop

    movq    %r10, %rdx            # advance A to the next row
    addq    $8, %r9               # advance to tmp[i+1]
    decq    %rdi
    jnz     .Lrow_loop

    ret
    .size atax, .-atax

    .section .note.GNU-stack,"",@progbits
