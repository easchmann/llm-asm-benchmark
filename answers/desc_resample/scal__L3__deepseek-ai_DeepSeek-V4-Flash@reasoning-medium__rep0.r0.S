.text
.globl scal
.type scal, @function

scal:
    // void scal(long n, double a, double *x)
    // rdi = n, xmm0 = a, rsi = x

    testq %rdi, %rdi
    jle .Lend                 // if n <= 0, return

    movq %rsi, %r8            // r8 = x
    movq %rdi, %rcx           // rcx = n

    // Broadcast a to all four double lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

.Lloop4:
    cmpq $4, %rcx
    jl .Lloop2
    vmovupd (%r8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r8)
    addq $32, %r8
    subq $4, %rcx
    jmp .Lloop4

.Lloop2:
    cmpq $2, %rcx
    jl .Lloop1
    // Duplicate a into both double lanes of xmm1
    vmovddup %xmm0, %xmm1
    vmovupd (%r8), %xmm2
    vmulpd %xmm1, %xmm2, %xmm2
    vmovupd %xmm2, (%r8)
    addq $16, %r8
    subq $2, %rcx

.Lloop1:
    cmpq $1, %rcx
    jl .Lend
    vmovsd (%r8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd %xmm2, (%r8)

.Lend:
    ret

.size scal, .-scal
