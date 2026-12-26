.globl dot
.type dot, @function
dot:
    # rdi = n, rsi = x, rdx = y
    movq    %rdi, %rcx            # rcx = n
    shrq    $2, %rcx              # rcx = n / 4 (number of 4-element chunks)

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator = 0

    movq    %rsi, %r8             # r8 = current x pointer
    movq    %rdx, %r9             # r9 = current y pointer

    testq   %rcx, %rcx
    je      .Lscalar_setup        # skip vector loop if n < 4

.p2align 4
.Lvector_loop:
    vmovupd (%r8), %ymm1          # load 4 doubles from x
    vmovupd (%r9), %ymm2          # load 4 doubles from y
    vmulpd  %ymm2, %ymm1, %ymm1   # multiply
    vaddpd  %ymm1, %ymm0, %ymm0   # accumulate
    addq    $32, %r8              # advance x pointer by 4*8 bytes
    addq    $32, %r9              # advance y pointer by 4*8 bytes
    decq    %rcx
    jne     .Lvector_loop

.Lscalar_setup:
    # Horizontal sum of the 4 partial sums in ymm0
    vextractf128 $1, %ymm0, %xmm1     # high 128 bits -> xmm1
    vaddpd       %xmm1, %xmm0, %xmm0  # add high to low
    vhaddpd      %xmm0, %xmm0, %xmm0  # horizontal add within xmm0 -> result in low qword

    # Process remainder (n % 4) elements
    movq    %rdi, %rcx
    andq    $3, %rcx                # rcx = n % 4
    testq   %rcx, %rcx
    je      .Ldone

.p2align 4
.Lscalar_loop:
    vmovsd  (%r8), %xmm1            # load one double from x
    vmulsd  (%r9), %xmm1, %xmm1     # multiply by corresponding y
    vaddsd  %xmm1, %xmm0, %xmm0     # accumulate into scalar result
    addq    $8, %r8
    addq    $8, %r9
    decq    %rcx
    jne     .Lscalar_loop

.Ldone:
    ret
.size dot, .-dot
