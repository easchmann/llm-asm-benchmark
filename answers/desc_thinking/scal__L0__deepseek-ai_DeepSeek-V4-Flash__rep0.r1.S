.text
.globl scal
.type scal, @function

scal:
    # System V: rdi = n, xmm0 = a, rsi = x
    # xmm0 contains the double scalar a

    xorl %r8d, %r8d          # i = 0

    cmpq $4, %rdi
    jl .Lscalar_tail         # if n < 4, go to scalar loop

    # Broadcast a to ymm1 (4 doubles)
    vbroadcastsd %xmm0, %ymm1

    # Vector loop: while i <= n-4
    movq %rdi, %rcx
    subq $4, %rcx            # n-4

.Lvector_loop:
    vmovupd (%rsi,%r8,8), %ymm2
    vmulpd %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%r8,8)
    addq $4, %r8
    cmpq %r8, %rcx
    jge .Lvector_loop        # continue while n-4 >= i

    # Scalar tail loop: handles remaining 0-3 elements
.Lscalar_tail:
    cmpq %r8, %rdi
    jle .Ldone
    movsd (%rsi,%r8,8), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, (%rsi,%r8,8)
    incq %r8
    jmp .Lscalar_tail

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
.section .note.GNU-stack,"",@progbits
