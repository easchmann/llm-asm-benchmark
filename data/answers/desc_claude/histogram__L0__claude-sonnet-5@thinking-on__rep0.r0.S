    .text
    .globl histogram
    .type histogram, @function

histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist

    # Zero out hist[0..nbins-1]
    xor     %rax, %rax
.zero_loop:
    cmp     %rdx, %rax
    jge     .zero_done
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    jmp     .zero_loop
.zero_done:

    # Build histogram
    xor     %rax, %rax
.count_loop:
    cmp     %rdi, %rax
    jge     .count_done
    movq    (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    inc     %rax
    jmp     .count_loop
.count_done:

    ret

    .size histogram, . - histogram
