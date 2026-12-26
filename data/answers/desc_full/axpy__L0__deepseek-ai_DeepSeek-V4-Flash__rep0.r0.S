.globl axpy
.text

axpy:
    # System V AMD64: 
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # All arguments are as per the calling convention.

    # Prologue not strictly necessary, but we will keep stack aligned.
    pushq %rbp
    movq  %rsp, %rbp

    # Handle vectorization: process 4 doubles per iteration using AVX2.
    # Since n can be any value >= 1, we'll do a scalar tail for leftovers.

    vbroadcastsd %xmm0, %ymm0      # ymm0 = {a, a, a, a}

    xorl %eax, %eax                # loop index i = 0 (using rax as 64-bit)
    
    # Main loop: process 4 at a time, if n >= 4
    movq %rdi, %rcx
    shrq $2, %rcx                  # number of 4-element blocks
    testq %rcx, %rcx
    jz .Lscalar_loop

.Lvector_loop:
    vmovupd (%rsi,%rax,8), %ymm1   # load 4 x elements
    vmovupd (%rdx,%rax,8), %ymm2   # load 4 y elements
    vmulpd %ymm0, %ymm1, %ymm1     # a * x
    vaddpd %ymm1, %ymm2, %ymm2     # a*x + y
    vmovupd %ymm2, (%rdx,%rax,8)   # store back to y

    addq $4, %rax
    decq %rcx
    jnz .Lvector_loop

.Lscalar_loop:
    # Handle the leftover elements (n % 4)
    leaq (%rdi), %rcx
    andq $3, %rcx                  # n % 4
    testq %rcx, %rcx
    jz .Ldone

.Lscalar_one:
    movsd (%rsi,%rax,8), %xmm1     # x[i]
    mulsd %xmm0, %xmm1             # a*x[i]
    addsd (%rdx,%rax,8), %xmm1     # + y[i]
    movsd %xmm1, (%rdx,%rax,8)     # store y[i]
    incq %rax
    decq %rcx
    jnz .Lscalar_one

.Ldone:
    # Restore stack
    vzeroupper                      # clear upper halves of ymm registers (good practice)
    popq %rbp
    ret

.size axpy, .-axpy
