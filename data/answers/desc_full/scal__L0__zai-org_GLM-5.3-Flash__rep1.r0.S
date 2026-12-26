# void scal(long n, double a, double *x)
# x[i] = a * x[i]  for i in [0, n)
# GNU assembler, AT&T syntax, System V AMD64 ABI
#   rdi = n, xmm0 = a, rsi = x

    .text
    .globl scal
    .type  scal, @function
scal:
    # Broadcast the scalar a to all lanes:
    #   ymm1 = [a, a, a, a], xmm1 = [a, a]
    vbroadcastsd %xmm0, %ymm1

    movq %rdi, %rcx              # rcx = remaining count

.Lloop8:
    cmpq $8, %rcx                # 8 doubles (one full ymm) available?
    jl .Lloop4
    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    addq  $32, %rsi
    subq  $8, %rcx
    jmp .Lloop8

.Lloop4:
    cmpq $4, %rcx                # 4 doubles (one full xmm) available?
    jl .Lscalar
    vmovupd (%rsi), %xmm0
    vmulpd  %xmm1, %xmm0, %xmm0
    vmovupd %xmm0, (%rsi)
    addq  $16, %rsi
    subq  $4, %rcx

.Lscalar:
    testq %rcx, %rcx             # handle remaining 0..3 elements
    je .Ldone
.Lscalar_loop:
    vmovsd (%rsi), %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rsi)
    addq  $8, %rsi
    decq  %rcx
    jnz .Lscalar_loop

.Ldone:
    vzeroupper                   # clear upper ymm bits (AVX/SSE transition)
    ret

    .size scal, .-scal
