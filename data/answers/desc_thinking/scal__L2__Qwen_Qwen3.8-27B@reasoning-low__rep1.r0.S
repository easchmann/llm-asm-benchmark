    .text
    .globl scal
    .type scal, @function
scal:
    # System V ABI: n in rdi, a in xmm0, x in rsi
    # y = a * y in place

    vmovsd    xmm1, xmm0          # save scalar a for tail handling
    vmovddup  ymm0, xmm0          # ymm0 = [a, a, a, a]

    mov       rax, rdi            # rax = n
    and       rdi, rdi, -4       # rdi = (n/4)*4  (round down to multiple of 4)
    sub       rax, rdi            # rax = n % 4   (tail element count)

    mov       rcx, rdi
    shr       rcx, 2             # rcx = n/4  (number of main-loop iterations)

    # --- Main loop: 4 doubles per iteration ---
    .Lmain:
        vmovupd ymm2, [rsi]
        vpmulpd ymm2, ymm0
        vmovupd [rsi], ymm2
        add     rsi, 32
        dec     rcx
        jnz     .Lmain

    # --- Tail: at most 3 remaining elements ---
    test      rax, rax
    je        .Ldone

    mov       rdx, rax
    .Ltail:
        vmovsd  xmm2, [rsi]
        vmulsd  xmm2, xmm2, xmm1
        vmovsd  [rsi], xmm2
        add     rsi, 8
        dec     rdx
        jnz     .Ltail

.Ldone:
    ret

    .size scal, .-scal
