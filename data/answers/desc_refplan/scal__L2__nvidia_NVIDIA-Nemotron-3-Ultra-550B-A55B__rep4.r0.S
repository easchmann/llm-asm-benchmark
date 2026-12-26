.section .text
.globl scal
.type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    movq %rdi, %rax           # rax = n
    andq $-4, %rax            # rax = n & -4 (end of vector part)

    vpbroadcastsd %xmm0, %ymm0    # Broadcast scalar a to all 4 lanes of ymm0

    xorq %rcx, %rcx           # rcx = i = 0

.Lvector_loop:
    cmpq %rax, %rcx
    jge .Lscalar_loop

    vmovupd (%rsi, %rcx, 8), %ymm1      # Load 4 doubles (unaligned)
    vmulpd %ymm0, %ymm1, %ymm1          # Multiply by a
    vmovupd %ymm1, (%rsi, %rcx, 8)      # Store back (unaligned)

    addq $4, %rcx
    jmp .Lvector_loop

.Lscalar_loop:
    cmpq %rdi, %rcx
    jge .Ldone

    vmovsd (%rsi, %rcx, 8), %xmm1       # Load 1 double
    vmulsd %xmm0, %xmm1, %xmm1          # Multiply by a (low lane of xmm0)
    vmovsd %xmm1, (%rsi, %rcx, 8)       # Store back

    incq %rcx
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
