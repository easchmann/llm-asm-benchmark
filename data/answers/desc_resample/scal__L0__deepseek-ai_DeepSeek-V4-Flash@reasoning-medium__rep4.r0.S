.text
.globl scal
// void scal(long n, double a, double *x)
// rdi = n, xmm0 = a, rdx = x
scal:
    // Broadcast a to all lanes of ymm1 (AVX)
    vbroadcastsd %xmm0, %ymm1

    // r8 = n rounded down to a multiple of 4
    movq %rdi, %r8
    andq $-4, %r8

    // rax = i = 0
    xorq %rax, %rax

    // Vectorized loop over blocks of 4 doubles
    cmpq %r8, %rax
    jge .Ltail
.Lvector_loop:
    vmovupd (%rdx,%rax,8), %ymm2   // load 4 doubles
    vmulpd %ymm1, %ymm2, %ymm2     // x[i..i+3] *= a
    vmovupd %ymm2, (%rdx,%rax,8)   // store back
    addq $4, %rax
    cmpq %r8, %rax
    jl .Lvector_loop

    // Scalar tail for remaining elements
.Ltail:
    cmpq %rdi, %rax
    jge .Ldone
    movsd (%rdx,%rax,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rdx,%rax,8)
    incq %rax
    jmp .Ltail

.Ldone:
    vzeroupper                     // clear upper YMM state (good practice)
    ret
