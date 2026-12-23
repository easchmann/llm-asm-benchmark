.section .text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm1   # ymm1 = [a,a,a,a]
    xor %ecx, %ecx              # i = 0

    # If n >= 4, vectorize
    cmp $4, %rdi
    jl .Lscalar

    # Limit for vector loop: n-3 (last i such that i+3 < n)
    lea -3(%rdi), %rax

.Lvector_loop:
    cmp %rax, %rcx
    jge .Lscalar

    vmovupd (%rsi,%rcx,8), %ymm2   # x[i..i+3]
    vmovupd (%rdx,%rcx,8), %ymm3   # y[i..i+3]
    vmulpd %ymm2, %ymm1, %ymm4     # a*x
    vaddpd %ymm3, %ymm4, %ymm4     # a*x + y
    vmovupd %ymm4, (%rdx,%rcx,8)   # store

    add $4, %rcx
    jmp .Lvector_loop

.Lscalar:
    # Process remaining elements (0 to 3)
.Lscalar_loop:
    cmp %rdi, %rcx
    jge .Ldone

    movsd (%rsi,%rcx,8), %xmm2
    movsd (%rdx,%rcx,8), %xmm3
    mulsd %xmm0, %xmm2
    addsd %xmm3, %xmm2
    movsd %xmm2, (%rdx,%rcx,8)

    inc %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
