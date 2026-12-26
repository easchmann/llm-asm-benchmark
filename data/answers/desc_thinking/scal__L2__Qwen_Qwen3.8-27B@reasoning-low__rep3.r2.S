    .globl scal
scal:
    # rdi = n, xmm0 = a, rsi = x

    movq    %rdi, %rcx          # rcx = n (loop counter)
    vmovddup %xmm0, %xmm1       # xmm1 = [a, a]

.Lmain_loop:
    cmpq    $2, %rcx
    jl      .Lremainder         # if remaining < 2, handle remainder
    vmovupd (%rsi), %xmm2       # load 2 doubles
    vmulpd  %xmm1, %xmm2, %xmm2 # multiply by scalar
    vmovupd %xmm2, (%rsi)       # store back
    addq    $16, %rsi           # advance pointer by 2*8
    subq    $2, %rcx            # decrement count
    jmp     .Lmain_loop

.Lremainder:
    testq   %rcx, %rcx
    je      .Ldone
    movsd   (%rsi), %xmm3       # load one double
    mulsd   %xmm0, %xmm3        # multiply by a
    movsd   %xmm3, (%rsi)       # store back

.Ldone:
    vzeroupper
    ret
