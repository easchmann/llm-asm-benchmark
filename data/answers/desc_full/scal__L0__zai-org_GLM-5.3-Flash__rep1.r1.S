# void scal(long n, double a, double *x)
# x[i] = a * x[i]  for i in [0, n)
# GNU assembler, AT&T syntax, System V AMD64 ABI
#   rdi = n, xmm0 = a, rsi = x
#
# Vector widths (doubles):
#   ymm = 4 doubles, xmm = 2 doubles — handled correctly this time:
#   8 elements per main iteration = 2 x 32-byte ymm ops.

    .text
    .globl scal
    .type  scal, @function
scal:
    # Broadcast the scalar a:
    #   ymm1 = [a, a, a, a] (its low xmm is implicitly [a, a])
    vbroadcastsd %xmm0, %ymm1

    movq %rdi, %rcx           # rcx = remaining count

.Lloop8:
    cmpq $8, %rcx             # at least 8 doubles left?
    jl .Lloop4
    vmovupd    (%rsi), %ymm0
    vmulpd     %ymm1, %ymm0, %ymm0
    vmovupd    %ymm0, (%rsi)
    vmovupd    32(%rsi), %ymm0
    vmulpd     %ymm1, %ymm0, %ymm0
    vmovupd    %ymm0, 32(%rsi)
    addq  $64, %rsi           # 8 doubles = 64 bytes
    subq  $8, %rcx
    jmp .Lloop8

.Lloop4:
    cmpq $4, %rcx             # at least 4 doubles (one full ymm) left?
    jl .Lloop2
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq  $32, %rsi           # 4 doubles = 32 bytes
    subq  $4, %rcx

.Lloop2:
    cmpq $2, %rcx             # at least 2 doubles (one full xmm) left?
    jl .Lscalar
    vmovupd (%rsi), %xmm0
    vmulpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rsi)
    addq  $16, %rsi           # 2 doubles = 16 bytes
    subq  $2, %rcx

.Lscalar:
    testq %rcx, %rcx          # handle remaining 0 or 1 elements
    je .Ldone
    vmovsd (%rsi), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)

.Ldone:
    vzeroupper                # clear upper ymm bits (AVX/SSE transition)
    ret

    .size scal, .-scal
