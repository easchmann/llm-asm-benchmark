.globl scal
.type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Save no registers (only caller-saved used)

    # Broadcast a into ymm0 (low lane is a for scalar tail)
    vbroadcastsd %xmm0, %ymm0

    # Compute vector end: rax = n & -4 (round down to multiple of 4)
    mov %rdi, %rax
    and $-4, %rax

    # Vector loop index
    xor %rcx, %rcx
    cmpq %rax, %rcx
    jae .Ltail

.Lvector:
    # Load 4 doubles (32 bytes) from x+rcx*8
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply each by a
    vmulpd %ymm0, %ymm1, %ymm1
    # Store back
    vmovupd %ymm1, (%rsi,%rcx,8)
    add $4, %rcx
    cmpq %rax, %rcx
    jb .Lvector

.Ltail:
    # Scalar tail loop: handles remaining elements until i == n
    cmpq %rdi, %rcx
    jae .Ldone
.Lscalar:
    # x[i] *= a
    vmovsd (%rsi,%rcx,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rcx,8)
    inc %rcx
    cmpq %rdi, %rcx
    jb .Lscalar

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
