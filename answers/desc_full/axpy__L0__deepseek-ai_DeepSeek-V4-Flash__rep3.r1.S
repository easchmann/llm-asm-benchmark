    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)

    # Check if n is small (handle scalar case for n < 4)
    cmp $4, %rdi
    jl  .Lscalar_all

    # Broadcast 'a' to all elements of ymm register
    vbroadcastsd %xmm0, %ymm0

    # Main vectorized loop processing 4 doubles at a time
    xor %rax, %rax              # i = 0
    mov %rdi, %rcx             # save original n
    shr $2, %rcx               # number of 4-element iterations
    test %rcx, %rcx
    je  .Lvector_done

    .Lvector_loop:
        vmovupd (%rsi, %rax, 8), %ymm1    # load 4 x elements
        vmovupd (%rdx, %rax, 8), %ymm2    # load 4 y elements
        vfmadd231pd %ymm1, %ymm0, %ymm2   # y = a*x + y
        vmovupd %ymm2, (%rdx, %rax, 8)    # store 4 y elements
        add $4, %rax
        dec %rcx
        jnz .Lvector_loop

    .Lvector_done:
        # Handle remaining elements (n % 4)
        mov %rdi, %rcx
        and $3, %rcx                    # remainder
        jz  .Ldone

        # Scalar loop for remaining elements
        .Lscalar_loop:
            vmovsd (%rsi, %rax, 8), %xmm1   # load x[i]
            vmovsd (%rdx, %rax, 8), %xmm2   # load y[i]
            vfmadd231sd %xmm1, %xmm0, %xmm2 # y[i] = a*x[i] + y[i]
            vmovsd %xmm2, (%rdx, %rax, 8)   # store y[i]
            inc %rax
            dec %rcx
            jnz .Lscalar_loop
        jmp .Ldone

    # Fallback scalar version for n < 4
    .Lscalar_all:
        xor %rax, %rax
        mov %rdi, %rcx
        jmp .Lscalar_loop

    .Ldone:
        vzeroupper                       # clear upper bits of ymm registers
        ret

.size axpy, .-axpy
