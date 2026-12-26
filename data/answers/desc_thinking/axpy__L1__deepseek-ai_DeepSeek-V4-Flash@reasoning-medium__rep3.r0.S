.globl axpy
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar a to all 4 doubles in ymm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [a, a, a, a]

    # Compute n4 = n & ~3, tail = n & 3
    movq %rdi, %rcx             # rcx = n
    movq %rcx, %r8              # r8  = n
    andq $3, %r8                # r8  = n % 4
    subq %r8, %rcx              # rcx = n4 (multiple of 4)
    jz  .Ltail                  # if n4 == 0, skip main loop

.Lloop:
    # Process 4 doubles per iteration using AVX
    vmovupd (%rsi), %ymm1       # ymm1 = x[i..i+3]
    vmovupd (%rdx), %ymm2       # ymm2 = y[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1 # ymm1 = a * x[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1 # ymm1 = a*x + y
    vmovupd %ymm1, (%rdx)       # store result to y
    addq    $32, %rsi           # advance x by 4 doubles
    addq    $32, %rdx           # advance y by 4 doubles
    subq    $4, %rcx            # loop counter -= 4
    jnz     .Lloop

.Ltail:
    # Process remaining 0..3 elements scalar with SSE2
    testq   %r8, %r8
    jz      .Ldone
.Ltail_loop:
    movsd   (%rsi), %xmm1       # x[i]
    movsd   (%rdx), %xmm2       # y[i]
    mulsd   %xmm0, %xmm1        # a * x[i]
    addsd   %xmm2, %xmm1        # + y[i]
    movsd   %xmm1, (%rdx)       # store back
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %r8
    jnz     .Ltail_loop
.Ldone:
    ret
