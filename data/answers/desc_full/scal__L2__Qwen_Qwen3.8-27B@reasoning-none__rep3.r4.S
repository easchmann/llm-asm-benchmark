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
    subq    $16, %rsp          # allocate 16 bytes, now rsp is 16-byte aligned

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
    cmpq    $0, %rcx
    je      .Ldone

    # Use the low 128 bits of ymm0 as broadcasted 'a' for xmm operations
    # Actually, let's just use scalar/mmx style for the tail
    # xmm1 will hold 'a' as a scalar double
    movsd   (%rsp), %xmm1       # xmm1 = 'a'

.Ltail_loop:
    # Process one double at a time for the tail (simpler and correct)
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11)
    addq    $8, %r11
    subq    $1, %rcx
    cmpq    $0, %rcx
    jne     .Ltail_loop

.Ldone:
    addq    $16, %rsp
    vzeroupper
    ret

    .size scal, .-scal
