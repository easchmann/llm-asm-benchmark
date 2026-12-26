    .text
    .globl scal
    .type scal, @function

scal:
    # void scal(long n, double a, double *x)
    # System V: rdi=n, xmm0=a, rsi=x

    movq    %rdi, %rcx          # rcx = n (number of elements)
    testq   %rcx, %rcx
    jle     .Ldone              # If n <= 0, just return (n is guaranteed >=1, but safe)

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a, a, a, a}

    movq    %rsi, %rax          # rax = current pointer into x

    # If fewer than 4 elements, skip vector loop
    cmpq    $4, %rcx
    jl      .Ltail

    # Process 4 doubles at a time (32 bytes)
.Lvector_loop:
    vmovupd (%rax), %ymm1       # load 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1 # multiply by a
    vmovupd %ymm1, (%rax)       # store back
    addq    $32, %rax           # advance 32 bytes
    subq    $4, %rcx            # decrement counter by 4
    cmpq    $4, %rcx            # still have >=4 left?
    jge     .Lvector_loop

    # Handle remaining 1–3 elements scalar-wise
.Ltail:
    testq   %rcx, %rcx
    jle     .Ldone

.Lscalar_loop:
    vmulsd  (%rax), %xmm0, %xmm1  # x[i] * a
    vmovsd  %xmm1, (%rax)         # store back
    addq    $8, %rax              # next element
    decq    %rcx
    jg      .Lscalar_loop

.Ldone:
    vzeroupper                    # clear upper YMM state
    ret

.size scal, .-scal
