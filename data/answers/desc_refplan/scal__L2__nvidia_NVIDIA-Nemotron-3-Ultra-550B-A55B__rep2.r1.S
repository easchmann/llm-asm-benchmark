.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # rsi = x (double *)
    # xmm0 = a (double)

    # Broadcast scalar a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # rax = n & -4  (last index of vector part, multiple of 4)
    mov %rdi, %rax
    and $-4, %rax

    # rcx = element index i = 0
    xor %rcx, %rcx

    # Vector loop: process 4 doubles per iteration (256-bit)
    cmp $0, %rax
    je .Lscalar_loop
.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1      # load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1          # multiply by a
    vmovupd %ymm1, (%rsi, %rcx, 8)      # store 4 doubles
    add $4, %rcx
    cmp %rax, %rcx
    jl .Lvector_loop

    # Scalar loop: process remaining 1-3 elements
.Lscalar_loop:
    cmp %rdi, %rcx
    jge .Ldone
    vmovsd (%rsi, %rcx, 8), %xmm1       # load one double
    vmulsd %xmm0, %xmm1, %xmm1          # multiply by a (low lane of xmm0)
    vmovsd %xmm1, (%rsi, %rcx, 8)       # store one double
    inc %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
