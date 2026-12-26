.file "scal.S"
.text
.globl scal
.type scal, @function

scal:
    # void scal(long n, double a, double *x)
    # rdi = n, xmm0 = a, rsi = x

    movq %rdi, %rax         # rax = n
    movq %rax, %rdx         # rdx = n
    andq $1, %rdx           # rdx = n % 2 (remainder)
    shrq $1, %rax           # rax = n / 2 (number of pairs)

    # Duplicate a into both 64‑bit lanes of xmm1
    movapd %xmm0, %xmm1
    unpcklpd %xmm0, %xmm1   # xmm1 = { a, a }

    xorl %ecx, %ecx         # i = 0

    testq %rax, %rax
    jz .Lscalar_rem

.Lpair_loop:
    movupd (%rsi,%rcx,8), %xmm2
    mulpd %xmm1, %xmm2      # xmm2 = a * x[i:i+1]
    movupd %xmm2, (%rsi,%rcx,8)
    addq $2, %rcx
    decq %rax
    jnz .Lpair_loop

.Lscalar_rem:
    testq %rdx, %rdx
    jz .Ldone
    movsd (%rsi,%rcx,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi,%rcx,8)

.Ldone:
    ret

.size scal, .-scal
