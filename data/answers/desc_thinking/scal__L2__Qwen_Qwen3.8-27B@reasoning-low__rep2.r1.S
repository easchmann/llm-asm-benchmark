    .globl scal
    .type scal, @function

scal:
    # Entry: %rdi = n, %xmm0 = a, %rsi = x
    # Broadcast scalar a into a 256-bit register
    vbroadcastsd %xmm0, %ymm1

    movq  %rdi, %rcx          # rcx = remaining element count

    # If fewer than 4 elements, skip to scalar tail
    cmpq  $4, %rcx
    jl    .Ltail

.Lloop:
    vmovupd (%rsi), %ymm0     # load 4 doubles
    vmulpd  %ymm1, %ymm0, %ymm0   # x[i..i+3] *= a
    vmovupd %ymm0, (%rsi)     # store back
    addq  $32, %rsi
    subq  $4, %rcx
    cmpq  $4, %rcx
    jge   .Lloop

.Ltail:
    # Process remaining 0-3 elements with scalar SSE
    # (a is available in %xmm1, the low half of %ymm1)
    jz    .Lend

.Ltail_loop:
    movsd (%rsi), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rsi)
    addq  $8, %rsi
    decq  %rcx
    jnz   .Ltail_loop

.Lend:
    vzeroupper
    ret
