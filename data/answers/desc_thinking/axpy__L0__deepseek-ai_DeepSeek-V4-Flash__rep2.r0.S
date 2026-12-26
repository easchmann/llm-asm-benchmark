    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Function signature:
    #   void axpy(long n, double a, const double *x, double *y)
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double*)
    #   rdx = y (double*)

    # Save callee-saved registers we plan to use (if any)
    pushq   %rbp
    movq    %rsp, %rbp

    # We'll use just a few registers, so no extra saves needed.

    # Broadcast 'a' into all lanes of an AVX register
    vbroadcastsd %xmm0, %ymm0

    # Process 4 doubles (32 bytes) per iteration using AVX2
    xorl    %eax, %eax              # i = 0
.Lloop:
    cmpq    %rax, %rdi              # if (i >= n) break
    jle     .Ldone

    # Check if we can do a vector of 4 (check if at least 4 elements remain)
    leaq    -4(%rdi), %rcx          # rcx = n - 4
    cmpq    %rcx, %rax              # if i > n-4, only scalar loop
    jg      .Lscalar

    # Vector path: 4 elements at a time
    vmovupd (%rsi,%rax,8), %ymm1    # load 4 x[i]
    vmovupd (%rdx,%rax,8), %ymm2    # load 4 y[i]
    vfmadd231pd %ymm1, %ymm0, %ymm2 # y[i] = a*x[i] + y[i]
    vmovupd %ymm2, (%rdx,%rax,8)    # store back

    addq    $4, %rax
    jmp     .Lloop

.Lscalar:
    # Scalar loop for leftover elements (0 to 3)
.Lscalar_loop:
    cmpq    %rax, %rdi              # if (i >= n) done
    jle     .Ldone

    movsd   (%rsi,%rax,8), %xmm1    # load x[i]
    movsd   (%rdx,%rax,8), %xmm2    # load y[i]
    mulsd   %xmm0, %xmm1            # a * x[i]
    addsd   %xmm2, %xmm1            # + y[i]
    movsd   %xmm1, (%rdx,%rax,8)    # store y[i]

    incq    %rax
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper                      # clear upper half of YMM regs (clean exit)

    popq    %rbp
    ret
    .size axpy, .-axpy
