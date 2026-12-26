    .file   "dot.s"
    .globl  dot
    .type   dot, @function
    .p2align 4

dot:
    # rdi = n (long)
    # rsi = x
    # rdx = y
    # return in xmm0

    # Check if n is 0 (though spec says n >= 1, be safe)
    test    rdi, rdi
    jle     .Lreturn_zero

    # Initialize accumulator to 0
    xorps   xmm0, xmm0

    # Save n in rcx
    mov     rcx, rdi

    # Check if n is odd
    test    rcx, $1
    jne     .Lhandle_odd

.Lhandle_even:
    # n is even
    shr     rcx, 1         # rcx = n/2 iterations

.Lloop_even:
    movupd  xmm1, [rsi]
    movupd  xmm2, [rdx]
    mulpd   xmm1, xmm2
    addpd   xmm0, xmm1

    add     rsi, $16
    add     rdx, $16
    dec     rcx
    jne     .Lloop_even

    jmp     .Ldone

.Lhandle_odd:
    # n is odd
    # Process the last element: x[n-1] * y[n-1]
    # x pointer to last: x + (n-1) * 8
    # y pointer to last: y + (n-1) * 8

    # Compute offset for last element
    lea     rax, [rsi + rcx*8 - 8]   # &x[n-1]
    lea     rbx, [rdx + rcx*8 - 8]   # &y[n-1]

    movsd   xmm1, [rax]
    movsd   xmm2, [rbx]
    mulsd   xmm1, xmm2
    addsd   xmm0, xmm1

    # Now process n-1 elements (which is even)
    dec     rcx
    shr     rcx, 1     # rcx = (n-1)/2 iterations

.Lloop_odd:
    movupd  xmm1, [rsi]
    movupd  xmm2, [rdx]
    mulpd   xmm1, xmm2
    addpd   xmm0, xmm1

    add     rsi, $16
    add     rdx, $16
    dec     rcx
    jne     .Lloop_odd

    jmp     .Ldone

.Lreturn_zero:
    xorps   xmm0, xmm0
    ret

.Ldone:
    # Sum the two halves of xmm0
    movupd  xmm1, xmm0
    punpckhpd xmm1, xmm1   # xmm1 = [s1, s1]
    addpd   xmm0, xmm1     # xmm0 = [s0+s1, s0+s1]
    # xmm0 now has the total in the low double
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
