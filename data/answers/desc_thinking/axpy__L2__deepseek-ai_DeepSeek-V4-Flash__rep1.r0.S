.globl axpy
.type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # n >= 1, use vectorization

    vbroadcastsd %xmm0, %ymm0       # ymm0 = {a, a, a, a}

    xor %ecx, %ecx                  # i = 0

    # Main loop: process 4 doubles per iteration
    .Lloop:
        cmp $4, %rdi
        jb .Ltail

        vmovupd (%rsi, %rcx, 8), %ymm1   # load 4 x values
        vmovupd (%rdx, %rcx, 8), %ymm2   # load 4 y values
        vfmadd231pd %ymm0, %ymm1, %ymm2  # ymm2 = a*x + y
        vmovupd %ymm2, (%rdx, %rcx, 8)   # store back

        add $4, %rcx
        sub $4, %rdi
        jmp .Lloop

    .Ltail:
        # Handle remaining elements, n < 4
        test %rdi, %rdi
        jz .Ldone

        .Ltail_loop:
            vmovsd (%rsi, %rcx, 8), %xmm1
            vmovsd (%rdx, %rcx, 8), %xmm2
            vfmadd231sd %xmm0, %xmm1, %xmm2
            vmovsd %xmm2, (%rdx, %rcx, 8)

            inc %rcx
            dec %rdi
            jnz .Ltail_loop

    .Ldone:
        vzeroupper
        ret
.size axpy, .-axpy
