    .text
    .globl axpy
    .type axpy, @function
axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    # We'll use loop unrolling by 4 (AVX2) but also handle remainder.

    # Check if n >= 4 and align? Since we can't assume alignment, we'll just process elements.
    # Use AVX2 for 4 doubles per iteration, scalar for remainder.

    xor eax, eax                    # i = 0
    # If n >= 4, we can do 4 at a time
    cmp $4, rdi
    jl  .Lscalar_loop               # if n < 4, just scalar loop

    # We'll process 4 doubles per iteration (AVX2)
    # Since n can be arbitrary, we'll loop with index i and condition i+3 < n

    vbroadcastsd %xmm0, %ymm0       # broadcast a to all 4 lanes

    # Main loop for 4 at a time
    .align 16
.Lloop4:
    # Check remaining count: we need at least 4 elements
    mov rdi, rcx                    # save n
    sub rdi, rax                    # remaining = n - i
    cmp $4, rdi
    jl  .Lscalar_loop               # go to scalar if less than 4 left

    # Load 4 x values and 4 y values
    vmovupd (%rsi,%rax,8), %ymm1    # x[i..i+3]
    vmovupd (%rdx,%rax,8), %ymm2    # y[i..i+3]

    # y = a*x + y
    vfmadd231pd %ymm1, %ymm0, %ymm2  # ymm2 = ymm1*ymm0 + ymm2

    vmovupd %ymm2, (%rdx,%rax,8)    # store back to y

    add $4, rax                     # i += 4
    jmp .Lloop4

    # Scalar loop for remainder
    .align 16
.Lscalar_loop:
    cmp %rdi, rax                   # i < n?
    jge .Ldone
    movsd (%rsi,%rax,8), %xmm1      # load x[i]
    mulsd %xmm0, %xmm1              # x[i] * a
    addsd (%rdx,%rax,8), %xmm1      # + y[i]
    movsd %xmm1, (%rdx,%rax,8)      # store to y[i]
    inc rax
    jmp .Lscalar_loop

.Ldone:
    vzeroupper                      # clear upper halves of ymm regs (good practice)
    ret
    .size axpy, .-axpy
