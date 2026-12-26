.text
.globl scal
.type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    movq    rdi, r8           # r8 = n
    movq    r8, rcx
    andq    $-4, rcx          # rcx = n & ~3
    shrq    $2, rcx           # rcx = number of 4-element groups

    vmovddup xmm0, ymm1      # ymm1 = [a, a, a, a]

.Lmain:
    testq   rcx, rcx
    jz      .Ltail
    vmovupd (rsi), ymm2       # ymm2 = load 4 doubles from x
    vmulpd  ymm1, ymm2, ymm2  # ymm2 = ymm1 * ymm2
    vmovupd ymm2, (rsi)       # store 4 doubles back to x
    addq    $32, rsi
    decq    rcx
    jmp     .Lmain

.Ltail:
    movq    r8, r9
    andq    $3, r9            # r9 = n % 4
    testq   r9, r9
    jz      .Ldone
.Ltail_loop:
    vmulsd  (rsi), xmm0, xmm1 # xmm1 = *x * a
    vmovsd  xmm1, (rsi)       # *x = xmm1
    addq    $8, rsi
    decq    r9
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
