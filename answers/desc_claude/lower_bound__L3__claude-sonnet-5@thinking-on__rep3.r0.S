    .text
    .globl lower_bound
    .type lower_bound,@function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n
# rsi = sorted
# rdx = q
# rcx = keys
# r8  = idx

lower_bound:
.outer_loop:
    testq   %rdx, %rdx
    jz      .done

    movq    (%rcx), %r11        # key = keys[i]
    xorq    %r9, %r9            # lo = 0
    movq    %rdi, %r10          # hi = n

.inner_loop:
    cmpq    %r10, %r9
    jge     .inner_done

    movq    %r9, %rax
    addq    %r10, %rax
    shrq    $1, %rax            # mid = (lo + hi) / 2

    cmpq    %r11, (%rsi,%rax,8) # flags = sorted[mid] - key
    jl      .go_right

    movq    %rax, %r10          # hi = mid
    jmp     .inner_loop

.go_right:
    leaq    1(%rax), %r9        # lo = mid + 1
    jmp     .inner_loop

.inner_done:
    movq    %r9, (%r8)          # idx[i] = lo

    addq    $8, %rcx            # keys++
    addq    $8, %r8             # idx++
    decq    %rdx                # q--
    jmp     .outer_loop

.done:
    ret

    .size lower_bound, .-lower_bound
