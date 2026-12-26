.text
.globl axpy
axpy:
    # System V: rdi = n, xmm0 = a, rsi = x, rdx = y
    # n is at least 1

    # Handle large n by processing in chunks of 4 (AVX2)
    movq    %rdi, %rcx          # rcx = n
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [a, a, a, a]

    # Main loop over 4 elements at a time
    xor     %rax, %rax
.Lloop:
    cmp     $4, %rcx
    jl      .Ltail

    vmovupd (%rsi,%rax,8), %ymm1   # load 4 x doubles
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 y doubles
    vfmadd231pd %ymm1, %ymm0, %ymm2 # y = a*x + y
    vmovupd %ymm2, (%rdx,%rax,8)   # store 4 y results

    add     $4, %rax
    sub     $4, %rcx
    jmp     .Lloop

.Ltail:
    # Handle remaining 1–3 elements with scalar SSE2
    test    %rcx, %rcx
    jz      .Ldone

    movsd   %xmm0, %xmm1           # xmm1 = a (scalar)
.Ltail_loop:
    movsd   (%rsi,%rax,8), %xmm2   # load x[i]
    movsd   (%rdx,%rax,8), %xmm3   # load y[i]
    mulsd   %xmm1, %xmm2           # a * x[i]
    addsd   %xmm2, %xmm3           # + y[i]
    movsd   %xmm3, (%rdx,%rax,8)   # store y[i]

    inc     %rax
    dec     %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper                     # clear upper AVX state (good practice)
    ret
