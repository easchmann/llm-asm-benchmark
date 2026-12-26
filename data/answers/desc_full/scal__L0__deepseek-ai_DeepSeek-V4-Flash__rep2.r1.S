    .text
    .globl scal
    .type scal, @function
scal:
    # System V calling convention:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double*)

    # If n <= 0, return (though spec says n >= 1, be safe)
    test %rdi, %rdi
    jle .Ldone

    # Broadcast a to both lanes of xmm1 for vector processing.
    # Using SSE2: copy xmm0 to xmm1, then unpack low to high.
    movapd %xmm0, %xmm1
    unpcklpd %xmm0, %xmm1   # xmm1 = [a, a]

    # Check if we can do the vector (2-wide) loop
    cmp $2, %rdi
    jl  .Lscalar

    # Number of pairs = n / 2
    mov %rdi, %rcx
    shr $1, %rcx

.Lpair_loop:
    movupd (%rsi), %xmm0    # load 2 doubles (unaligned)
    mulpd %xmm1, %xmm0      # multiply both by a
    movupd %xmm0, (%rsi)    # store back
    add $16, %rsi           # advance by 2 doubles
    dec %rcx
    jnz .Lpair_loop

    # If n was even, we are done
    test $1, %rdi
    jz  .Ldone

    # Odd case: handle the remaining last element
    movsd (%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    ret

.Lscalar:
    # n == 1 case
    movsd (%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)

.Ldone:
    ret
.size scal, .-scal
