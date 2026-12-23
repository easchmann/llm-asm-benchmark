    .globl scal
    .type scal, @function

scal:
    # void scal(long n, double a, double *x)
    #
    # System V calling convention for x86-64:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double *)
    #
    # We need to compute x[i] = a * x[i] for i = 0..n-1

    movq    %rdi, %r8          # save n in r8
    movq    %rsi, %r11         # r11 = x pointer (caller-saved)

    # Allocate stack space for broadcasting 'a'
    # At function entry, rsp is 16-byte aligned.
    subq    $16, %rsp          # allocate 16 bytes, now rsp is 16-byte aligned (since we subtracted 16)

    # Store 'a' (double in xmm0) on the stack
    movsd   %xmm0, (%rsp)

    # Broadcast 'a' into ymm0 using vbroadcastsd
    vbroadcastsd (%rsp), %ymm0  # ymm0 has 'a' in all 4 double lanes

    movq    %r8, %rcx           # rcx = n (loop counter)

    # Main loop: process 4 doubles at a time while we have at least 4
    cmpq    $4, %rcx
    jl      .Ltail

.Lmain_loop:
    vmovupd (%r11), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r11)
    addq    $32, %r11
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lmain_loop

.Ltail:
    # Handle remainder: rcx is 0, 1, 2, or 3
    cmpq    $3, %rcx
    jle     .Lcheck_2

    # rcx == 3: process 3 doubles
    # Process 2 with xmm, then 1 with scalar
    # Use the low 128 bits of ymm0 as broadcasted 'a' for xmm
    vmovq   %xmm0, %xmm1        # xmm1 = 'a' in low double
    vmovupd (%r11), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r11)
    addq    $16, %r11
    subq    $2, %rcx
    # Now rcx == 1, process 1 more
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2   # xmm1 still has 'a' in low double
    vmovsd  %xmm2, (%r11)
    jmp     .Ldone

.Lcheck_2:
    cmpq    $2, %rcx
    jle     .Lcheck_1

    # rcx == 2: process 2 doubles
    vmovq   %xmm0, %xmm1        # xmm1 = 'a' in low double
    vmovupd (%r11), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r11)
    jmp     .Ldone

.Lcheck_1:
    cmpq    $1, %rcx
    je      .Lone

.Ldone:
    addq    $16, %rsp
    vzeroupper
    ret

.Lone:
    vmovq   %xmm0, %xmm1        # xmm1 = 'a' in low double
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)
    addq    $16, %rsp
    vzeroupper
    ret

    .size scal, .-scal
