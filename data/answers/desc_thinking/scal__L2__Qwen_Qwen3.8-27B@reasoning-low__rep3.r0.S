    .globl scal
scal:
    # rdi = n, xmm0 = a, rdx = x

    movq    %rdi, %rcx          # rcx = n (loop counter)
    vmovddup %xmm0, %ymm1       # ymm1 = [a, a, a, a]

.Lmain_loop:
    cmpq    $4, %rcx
    jl      .Lremainder         # if remaining < 4, handle remainder
    vmovupd %ymm0, (%rdx)       # load 4 doubles
    vmulpd  %ymm1, %ymm0        # multiply by scalar
    vmovupd %ymm0, (%rdx)       # store back
    addq    $32, %rdx           # advance pointer by 4*8
    subq    $4, %rcx            # decrement count
    jmp     .Lmain_loop

.Lremainder:
.Lrem_loop:
    testq   %rcx, %rcx
    je      .Ldone
    movsd   (%rdx), %xmm2       # load scalar double
    mulsd   %xmm0, %xmm2        # multiply by a
    movsd   %xmm2, (%rdx)       # store back
    addq    $8, %rdx            # advance pointer by 1*8
    decq    %rcx                # decrement count
    jmp     .Lrem_loop

.Ldone:
    vzeroupper
    ret
