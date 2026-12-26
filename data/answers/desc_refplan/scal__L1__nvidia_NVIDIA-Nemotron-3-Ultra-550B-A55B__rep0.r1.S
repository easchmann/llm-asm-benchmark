.globl scal
.type scal, @function
scal:
    # rdi = n (number of elements)
    # rsi = x (pointer to array)
    # xmm0 = a (scalar multiplier)

    # Broadcast a to all 4 lanes of ymm0 for vector operations
    vbroadcastsd %xmm0, %ymm0

    # Initialize element index i = 0
    xor %rcx, %rcx

    # If n <= 3, skip vector loop entirely
    cmp $3, %rdi
    jle .Lscalar

    # rax = n rounded down to multiple of 4 (end index for vector loop)
    mov %rdi, %rax
    and $-4, %rax

.Lvector:
    # Load 4 doubles (256 bits) from x + 8*rcx
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by a (broadcast in ymm0)
    vmulpd %ymm0, %ymm1, %ymm1
    # Store back to x + 8*rcx
    vmovupd %ymm1, (%rsi,%rcx,8)

    add $4, %rcx
    cmp %rax, %rcx
    jne .Lvector

# Scalar tail loop for remaining 1-3 elements (or all elements if n <= 3)
.Lscalar:
    cmp %rdi, %rcx
    jge .Ldone

    # Load single double
    vmovsd (%rsi,%rcx,8), %xmm1
    # Multiply by a (low lane of ymm0 = original xmm0)
    vmulsd %xmm0, %xmm1, %xmm1
    # Store back
    vmovsd %xmm1, (%rsi,%rcx,8)

    inc %rcx
    jmp .Lscalar

.Ldone:
    # Clear upper halves of YMM registers before return
    vzeroupper
    ret

.size scal, .-scal
