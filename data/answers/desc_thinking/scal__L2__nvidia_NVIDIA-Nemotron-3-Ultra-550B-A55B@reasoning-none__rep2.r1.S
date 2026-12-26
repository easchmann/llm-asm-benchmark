.text
.globl scal
.type scal, @function
scal:
    # void scal(long n, double a, double *x)
    # rdi = n, xmm0 = a, rsi = x
    # Using AVX2: 256-bit YMM registers process 4 doubles per iteration.

    testq   %rdi, %rdi
    jle     .Lexit                      # if (n <= 0) return

    vbroadcastsd %xmm0, %ymm0           # ymm0 = [a, a, a, a]

    movq    %rdi, %rcx                  # rcx = n
    shrq    $2, %rcx                    # rcx = n / 4 (vector loop count)
    je      .Lscalar_loop               # if n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1               # load 4 doubles from x
    vmulpd  %ymm0, %ymm1, %ymm1         # multiply by scalar a
    vmovupd %ymm1, (%rsi)               # store 4 doubles to x
    addq    $32, %rsi                   # x += 4 * sizeof(double)
    decq    %rcx
    jne     .Lvector_loop

.Lscalar_loop:
    # Handle remaining 0-3 elements
    andq    $3, %rdi                    # rdi = n % 4
    je      .Lexit

.Lscalar_iter:
    vmulsd  %xmm0, (%rsi), %xmm1        # multiply scalar a with memory operand
    vmovsd  %xmm1, (%rsi)               # store result back
    addq    $8, %rsi
    decq    %rdi
    jne     .Lscalar_iter

.Lexit:
    vzeroupper                          # clean upper YMM state for legacy SSE code
    ret

.size scal, .-scal
