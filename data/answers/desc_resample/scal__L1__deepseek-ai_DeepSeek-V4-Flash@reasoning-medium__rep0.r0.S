.text
.globl scal
.type scal, @function

scal:
    # rdi = n, xmm0 = a, rdx = x
    vbroadcastsd %xmm0, %ymm0          # broadcast a to all lanes of ymm0

    movq    %rdi, %rcx                 # rcx = n (remaining count)
    xorl    %r8d, %r8d                 # i = 0

.Lloop:
    cmpq    $4, %rcx
    jl      .Ltail                     # if fewer than 4 elements left, go to scalar tail

    vmovupd (%rdx,%r8,8), %ymm1        # load 4 doubles (unaligned)
    vmulpd  %ymm1, %ymm0, %ymm1        # ymm1 = a * ymm1
    vmovupd %ymm1, (%rdx,%r8,8)        # store 4 doubles back

    addq    $4, %r8                    # advance index by 4
    subq    $4, %rcx                   # decrease remaining count by 4
    jmp     .Lloop

.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone                     # no remaining elements

.Ltail_loop:
    vmovsd  (%rdx,%r8,8), %xmm1        # load one double
    vmulsd  %xmm1, %xmm0, %xmm1        # xmm1 = a * xmm1
    vmovsd  %xmm1, (%rdx,%r8,8)        # store one double

    incq    %r8
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                          # avoid AVX transition penalties
    ret

.size scal, .-scal
