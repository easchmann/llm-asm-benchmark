    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n
    # xmm0 = a
    # rsi = x (array of double)

    # Broadcast scalar a to all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    # Save original n and compute vector count (n/4) and index
    mov %rdi, %rdx          # rdx = n (save)
    mov %rdi, %rcx
    shr $2, %rcx            # rcx = n / 4 (number of 4-element chunks)
    xor %r8d, %r8d          # r8 = 0 (index)

    # Vector loop: process 4 doubles at a time (if any)
    test %rcx, %rcx
    jz .Ltail_prep
.Lvloop:
    vmovupd (%rsi,%r8,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r8,8)
    add $4, %r8
    dec %rcx
    jnz .Lvloop

.Ltail_prep:
    # Remaining elements count = n % 4
    mov %rdx, %rcx
    and $3, %rcx
    jz .Ldone

    # Scalar loop for the tail (0 to 3 elements)
.Ltloop:
    movsd (%rsi,%r8,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi,%r8,8)
    inc %r8
    dec %rcx
    jnz .Ltloop

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
