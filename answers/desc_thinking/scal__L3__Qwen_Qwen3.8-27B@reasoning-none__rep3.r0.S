    .text
    .globl scal
    .type scal, @function

scal:
    # System V: rdi=n, xmm0=a, rdx=x
    # Save a in xmm1
    movapd xmm1, xmm0

    mov    rax, rdi      # rax = n
    mov    rcx, rdx      # rcx = x pointer

    # If n is odd, handle one element first
    test   rax, 1
    jne    .do_odd

    # n is even, go directly to pair loop
    jmp    .pair_loop

.do_odd:
    movsd  xmm2, QWORD PTR [rcx]
    mulsd  xmm2, xmm1
    movsd  QWORD PTR [rcx], xmm2
    add    rcx, 8
    sub    rax, 1

.pair_loop:
    test   rax, 1
    je     .finish

    # Process 2 doubles
    movapd xmm2, QWORD PTR [rcx]
    mulpd  xmm2, xmm1
    movapd QWORD PTR [rcx], xmm2
    add    rcx, 16
    sub    rax, 2
    jmp    .pair_loop

.finish:
    ret

    .size scal, .-scal
