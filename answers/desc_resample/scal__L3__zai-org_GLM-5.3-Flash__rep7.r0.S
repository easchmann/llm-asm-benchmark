# void scal(long n, double a, double *x)
# Multiplies each element of x[0..n-1] by a, in place.
# Uses AVX: processes 4 doubles per iteration, remainder scalars.

    .text
    .globl scal
scal:
    # rdi = n, xmm0 = a, rsi = x
    test %rdi, %rdi
    jz .Ldone

    # Broadcast a into all 4 lanes of ymm0
    vmovddup %xmm0, %xmm0
    vmovddup %xmm0, %ymm0

    # r8 = n - (n % 4)   (number of elements handled by vector loop)
    mov %rdi, %r8
    and $-4, %r8

    # r9 = n % 4         (number of remaining scalar elements)
    mov %rdi, %r9
    and $3, %r9

    # rcx = x + r8       (end pointer for the vector loop)
    lea (%rsi, %r8, 8), %rcx
    mov %rsi, %rdx              # rdx = current pointer

.Lvecloop:
    cmp %rcx, %rdx
    je .Ltail
    vmovupd (%rdx), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)
    add $32, %rdx
    jmp .Lvecloop

.Ltail:
    test %r9, %r9
    jz .Ldone

.Ltailloop:
    vmulsd (%rdx), %xmm0, %xmm1
    vmovsd %xmm1, (%rdx)
    add $8, %rdx
    dec %r9
    jnz .Ltailloop

.Ldone:
    vzeroupper
    ret
