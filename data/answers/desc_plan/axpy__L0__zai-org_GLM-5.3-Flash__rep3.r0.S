# axpy: y[i] = a * x[i] + y[i] for i = 0..n-1
# x86-64 Linux, System V, GNU assembler, AT&T syntax
# Uses AVX (256-bit) for the main loop, SSE2 scalar for the tail.
# Leaf function; no stack frame; uses the red zone for temporary storage.

    .text
    .globl axpy
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y

    # Broadcast scalar a to a full ymm register.
    # Store a in the red zone (legal for a leaf function), then broadcast.
    movsd   %xmm0, -8(%rsp)
    vbroadcastsd -8(%rsp), %ymm4          # ymm4 = {a,a,a,a}

    # Split n: r10 = n & ~3  (multiple of 4, main loop count)
    #          rcx = n & 3   (tail element count, 0..3)
    movq    %rdi, %r10
    andq    $-4, %r10
    movq    %rdi, %rcx
    andq    $3, %rcx

    # ---- Main loop: 4 doubles per iteration, AVX ----
    testq   %r10, %r10
    jz      .Ltail_check
.Lmain_loop:
    vmovupd (%rsi), %ymm1                 # load x[j..j+3]
    vmulpd  %ymm4, %ymm1, %ymm1           # a * x
    vmovupd (%rdx), %ymm2                 # load y[j..j+3]
    vaddpd  %ymm2, %ymm1, %ymm1           # a*x + y
    vmovupd %ymm1, (%rdx)                 # store result
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %r10
    jnz     .Lmain_loop

.Ltail_check:
    # ---- Tail loop: 1..3 doubles, scalar SSE2 ----
    # rsi/rdx already point at element (n & ~3).
    testq   %rcx, %rcx
    jz      .Ldone
.Ltail:
    movsd   (%rsi), %xmm1                 # x[i]
    mulsd   %xmm0, %xmm1                  # a * x[i]
    addsd   (%rdx), %xmm1                 # + y[i]
    movsd   %xmm1, (%rdx)                 # y[i] = result
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail

.Ldone:
    vzeroupper                             # avoid AVX-to-SSE transition penalty
    ret
