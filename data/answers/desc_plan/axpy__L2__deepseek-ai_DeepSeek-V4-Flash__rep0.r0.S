.globl axpy
axpy:
    # n in %rdi, a in %xmm0, x in %rsi, y in %rdx
    vbroadcastsd %xmm0, %ymm1       # broadcast a to all lanes

    movq    %rdi, %rcx              # save n
    movq    %rcx, %rax              # copy n to %rax
    shrq    $2, %rax                # n_full = n >> 2 (integer division by 4)

    xorq    %r8, %r8                # i = 0 (counter for elements processed)

    testq   %rax, %rax
    jz      .Ltail                  # if n_full == 0, skip main loop

.Lmain_loop:
    # process 4 doubles at x[i..i+3], y[i..i+3]
    lea     (%rsi,%r8,8), %r9       # x + i*8
    lea     (%rdx,%r8,8), %r10      # y + i*8

    vmovupd (%r9), %ymm2            # load x[i..i+3]
    vmovupd (%r10), %ymm3           # load y[i..i+3]
    vfmadd231pd %ymm2, %ymm1, %ymm3 # ymm3 = a*x + y
    vmovupd %ymm3, (%r10)           # store result

    addq    $4, %r8                 # i += 4
    decq    %rax
    jnz     .Lmain_loop

.Ltail:
    movq    %rcx, %rax
    andq    $3, %rax                # remainder = n & 3
    jz      .Ldone                  # if remainder == 0, done

    # handle 2 doubles if remainder >= 2
    cmpq    $2, %rax
    jl      .Lsingle

    lea     (%rsi,%r8,8), %r9       # x + i*8
    lea     (%rdx,%r8,8), %r10      # y + i*8
    vmovupd (%r9), %xmm2            # load x[i..i+1]
    vmovupd (%r10), %xmm3           # load y[i..i+1]
    vfmadd231pd %xmm2, %xmm1, %xmm3 # xmm3 = a*x + y
    vmovupd %xmm3, (%r10)           # store result

    addq    $2, %r8                 # i += 2
    subq    $2, %rax                # remainder -= 2

.Lsingle:
    testq   %rax, %rax
    jz      .Ldone                  # if remainder == 0, done

    # handle 1 double
    lea     (%rsi,%r8,8), %r9       # x + i*8
    lea     (%rdx,%r8,8), %r10      # y + i*8
    vmovsd  (%r9), %xmm2            # load x[i]
    vmovsd  (%r10), %xmm3           # load y[i]
    vfmadd231sd %xmm2, %xmm1, %xmm3 # xmm3 = a*x + y
    vmovsd  %xmm3, (%r10)           # store result

.Ldone:
    vzeroupper                      # clear upper 128 bits of YMM registers
    ret
