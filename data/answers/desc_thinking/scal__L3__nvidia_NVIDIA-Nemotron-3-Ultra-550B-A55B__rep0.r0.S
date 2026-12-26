.section .text
.globl scal
.type scal, @function
scal:
    .cfi_startproc
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0          # broadcast scalar to all 4 lanes of ymm0

    mov %rdi, %rcx
    shr $2, %rcx                       # rcx = n / 4
    test %rcx, %rcx
    jz 1f                              # skip vector loop if n < 4

2:  # vector loop: process 4 doubles per iteration
    vmovupd (%rsi), %ymm1
    vmulpd %ymm0, %ymm1, %ymm1         # ymm1 = ymm1 * ymm0 (commutative)
    vmovupd %ymm1, (%rsi)
    add $32, %rsi
    dec %rcx
    jnz 2b

1:  # remainder handling
    mov %rdi, %rax
    and $3, %rax                       # rax = n % 4
    cmp $2, %rax
    jl 3f                              # if remainder < 2, check for 1 element

    # process 2 elements
    vmovupd (%rsi), %xmm1
    vmulpd %xmm0, %xmm1, %xmm1         # xmm1 = xmm1 * xmm0
    vmovupd %xmm1, (%rsi)
    add $16, %rsi

3:
    test $1, %rdi
    jz 4f                              # no single element left

    # process 1 element
    movsd (%rsi), %xmm1
    mulsd %xmm0, %xmm1                 # xmm1 = xmm1 * xmm0
    movsd %xmm1, (%rsi)

4:
    vzeroupper                         # avoid AVX-SSE transition penalty
    ret
    .cfi_endproc
.size scal, .-scal
