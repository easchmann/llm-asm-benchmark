    .text
    .globl scal
    .type scal, @function

scal:
    # rdi = n, rsi = x, xmm0 = a
    # Broadcast a into all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    # rax = n & -4  (vector count, multiples of 4)
    mov %rdi, %rax
    and $-4, %rax

    # rcx = i = 0
    xor %rcx, %rcx

    # If n < 4, skip vector loop
    test %rax, %rax
    jz .Lscalar_loop

.Lvector_loop:
    # Load 4 doubles from x + 8*i
    vmovupd (%rsi,%rcx,8), %ymm1
    # Multiply by a (broadcast)
    vmulpd %ymm0, %ymm1, %ymm1
    # Store back
    vmovupd %ymm1, (%rsi,%rcx,8)

    # i += 4
    add $4, %rcx
    # Compare with rax
    cmp %rax, %rcx
    jl .Lvector_loop

.Lscalar_loop:
    # rcx now points at current index
    cmp %rdi, %rcx
    jge .Ldone

    # Load scalar x[i], multiply by a (low double in xmm0)
    movsd (%rsi,%rcx,8), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, (%rsi,%rcx,8)

    inc %rcx
    jmp .Lscalar_loop

.Ldone:
    # Clear upper parts of YMM registers (state clean for return)
    vzeroupper
    ret
   
.size scal, .-scal
