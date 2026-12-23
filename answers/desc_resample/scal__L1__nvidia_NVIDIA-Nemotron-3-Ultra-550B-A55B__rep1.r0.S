.text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)
    # We'll use AVX2 (YMM registers) for 4 doubles per iteration.

    vbroadcastsd ymm0, xmm0        # ymm0 = [a, a, a, a]
    mov rcx, rdi                   # rcx = n
    mov rdx, rsi                   # rdx = pointer to x
    cmp rcx, 4
    jl .Lremainder                 # if n < 4, jump to remainder handling

.Lvector_loop:
    vmovupd ymm1, [rdx]            # load 4 doubles (unaligned)
    vmulpd ymm1, ymm1, ymm0        # multiply by a
    vmovupd [rdx], ymm1            # store back
    add rdx, 32                    # advance pointer by 4*8 = 32 bytes
    sub rcx, 4
    cmp rcx, 4
    jge .Lvector_loop

.Lremainder:
    test rcx, rcx
    jz .Ldone
    # rcx is 1, 2, or 3. Use scalar instructions (xmm0 still holds a in low 64 bits).
.Lscalar_loop:
    vmovsd xmm1, [rdx]             # load one double
    vmulsd xmm1, xmm1, xmm0        # multiply by a
    vmovsd [rdx], xmm1             # store back
    add rdx, 8
    dec rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper                     # clean upper YMM state for SSE compatibility
    ret
.size scal, .-scal
