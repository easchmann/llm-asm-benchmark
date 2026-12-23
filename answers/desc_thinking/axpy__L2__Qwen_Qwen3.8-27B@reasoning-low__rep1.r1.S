.globl axpy
.type axpy, @function

axpy:
    # System V calling convention:
    #   rdi  = n
    #   xmm0 = a
    #   rsi  = x
    #   rdx  = y

    # Handle n < 4 directly with scalar SSE2
    cmpq    $4, %rdi
    jb      .Lsmall

    # --- n >= 4: AVX2 main loop (4 doubles per iteration) ---
    vbroadcastsd %xmm0, %ymm0      # ymm0 = [a, a, a, a]
    movq     %rdi, %rcx
    shrq     $2, %rcx              # rcx = n / 4

.Lmain:
    vmovupd  (%rsi), %ymm1         # ymm1 = x[0..3]
    vmulpd   %ymm0, %ymm1, %ymm2  # ymm2 = a * x[0..3]
    vaddpd   (%rdx), %ymm2, %ymm2 # ymm2 = y[0..3] + a*x[0..3]
    vmovupd  %ymm2, (%rdx)        # y[0..3] = ymm2
    addq     $32, %rsi
    addq     $32, %rdx
    decq     %rcx
    jne      .Lmain

    # --- Remainder: n % 4 elements ---
    movq     %rdi, %rax
    andq     $3, %rax
    cmpq     $0, %rax
    je       .Ldone
    cmpq     $1, %rax
    je       .Lrem1
    cmpq     $2, %rax
    je       .Lrem2

.Lrem3:
    movsd    (%rsi), %xmm2
    mulsd    %xmm0, %xmm2
    addsd    (%rdx), %xmm2
    movsd    %xmm2, (%rdx)
    movsd    8(%rsi), %xmm2
    mulsd    %xmm0, %xmm2
    addsd    8(%rdx), %xmm2
    movsd    %xmm2, 8(%rdx)
    movsd    16(%rsi), %xmm2
    mulsd    %xmm0, %xmm2
    addsd    16(%rdx), %xmm2
    movsd    %xmm2, 16(%rdx)
    jmp      .Ldone

.Lrem2:
    movsd    (%rsi), %xmm2
    mulsd    %xmm0, %xmm2
    addsd    (%rdx), %xmm2
    movsd    %xmm2, (%rdx)
    movsd    8(%rsi), %xmm2
    mulsd    %xmm0, %xmm2
    addsd    8(%rdx), %xmm2
    movsd    %xmm2, 8(%rdx)
    jmp      .Ldone

.Lrem1:
    movsd    (%rsi), %xmm2
    mulsd    %xmm0, %xmm2
    addsd    (%rdx), %xmm2
    movsd    %xmm2, (%rdx)
    jmp      .Ldone

.Ldone:
    vzeroupper
    ret

    # --- n < 4: scalar-only path ---
.Lsmall:
    cmpq     $1, %rdi
    je       .Lrem1
    cmpq     $2, %rdi
    je       .Lrem2
    # n == 3
    jmp      .Lrem3

.size axpy, .-axpy
