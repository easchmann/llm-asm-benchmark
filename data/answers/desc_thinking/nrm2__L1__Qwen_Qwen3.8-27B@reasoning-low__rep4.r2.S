    .code64
    .globl nrm2
    .type nrm2, @function

nrm2:
    # rdi = n, rsi = x
    # Return in xmm0

    xorps   xmm0, xmm0              # accumulator = 0

    mov     rax, rdi
    and     $1, rax                  # rax = n % 2 (remainder)

    mov     rcx, rdi
    and     $-2, rcx                 # rcx = n & ~1 (multiple of 2)

.Lmain_loop:
    test    rcx, rcx
    jle     .Lremainder
    movupd  xmm1, (rsi)
    mulpd   xmm1, xmm1
    addpd   xmm0, xmm1
    add     $16, rsi
    sub     $2, rcx
    jmp     .Lmain_loop

.Lremainder:
    # Handle remaining scalar element if n is odd
    test    rax, rax
    jz      .Lhsum
    movsd   xmm1, (rsi)
    mulsd   xmm1, xmm1
    addsd   xmm0, xmm1

.Lhsum:
    # Horizontal sum: xmm0 = [a, b], result = a + b
    movhps  xmm1, xmm0              # xmm1 = [b, b]
    addsd   xmm0, xmm1              # xmm0[0] = a + b

.Lsqrt:
    sqrtsd  xmm0, xmm0
    ret

    .size nrm2, .-nrm2
