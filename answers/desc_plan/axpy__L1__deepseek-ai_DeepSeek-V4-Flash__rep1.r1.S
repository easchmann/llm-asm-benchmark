    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments:
    #   rdi = n
    #   xmm0 = a
    #   rsi = x
    #   rdx = y

    # If n < 4, skip main loop
    cmp     $4, %rdi
    jl      .Ltail

    # Broadcast a into ymm1 (4 doubles)
    vbroadcastsd %xmm0, %ymm1

    # Main loop counter: rcx = 0
    xor     %ecx, %ecx

    # Compute loop bound: n - 4
    lea     -4(%rdi), %rax

.Lmain_loop:
    # Process 4 elements per iteration
    vmovupd (%rsi,%rcx,8), %ymm2   # load 4 x[i]
    vmovupd (%rdx,%rcx,8), %ymm3   # load 4 y[i]
    vmulpd  %ymm1, %ymm2, %ymm2    # a * x[i]
    vaddpd  %ymm3, %ymm2, %ymm4    # + y[i]
    vmovupd %ymm4, (%rdx,%rcx,8)   # store result

    add     $4, %rcx
    cmp     %rax, %rcx
    jle     .Lmain_loop            # continue if rcx <= n-4

    # After main loop, rcx = number of processed elements
    # Tail: remaining = n - rcx
    mov     %rdi, %r8
    sub     %rcx, %r8
    jz      .Ldone

.Ltail:
    # Process 2-element chunks with SSE2
    cmp     $2, %r8
    jl      .Ltail_single

    # Load 2 doubles from x and y
    movupd  (%rsi,%rcx,8), %xmm2
    movupd  (%rdx,%rcx,8), %xmm3

    # Duplicate a in both lanes of xmm0
    movddup %xmm0, %xmm5
    mulpd   %xmm5, %xmm2           # a * x[i]
    addpd   %xmm3, %xmm2           # + y[i]
    movupd  %xmm2, (%rdx,%rcx,8)

    add     $2, %rcx
    sub     $2, %r8
    jmp     .Ltail

.Ltail_single:
    # One element remains (r8 == 1)
    test    %r8, %r8
    jz      .Ldone

    # Load single double
    movsd   (%rsi,%rcx,8), %xmm2
    movsd   (%rdx,%rcx,8), %xmm3
    mulsd   %xmm0, %xmm2           # a * x[i]
    addsd   %xmm3, %xmm2           # + y[i]
    movsd   %xmm2, (%rdx,%rcx,8)

.Ldone:
    vzeroupper                     # clear upper AVX state
    ret
    .size axpy, .-axpy
