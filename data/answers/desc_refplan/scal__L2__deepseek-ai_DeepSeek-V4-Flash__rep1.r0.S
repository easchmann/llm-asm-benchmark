.text
.globl scal
.type scal, @function

scal:
    # n in rdi, x in rsi, a in xmm0
    # compute vector end: n & ~3
    movq %rdi, %rax
    andq $-4, %rax           # rax = n - (n % 4)

    # broadcast a to ymm0 for vector multiplication
    vbroadcastsd %xmm0, %ymm0

    # vector loop
    xorq %rcx, %rcx          # i = 0
    cmpq %rax, %rcx
    jae .Lscalar_loop_start

.Lvector_loop:
    vmovupd (%rsi, %rcx, 8), %ymm1   # load x[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1       # multiply by a
    vmovupd %ymm1, (%rsi, %rcx, 8)   # store back
    addq $4, %rcx
    cmpq %rax, %rcx
    jb .Lvector_loop

.Lscalar_loop_start:
    cmpq %rdi, %rcx          # i < n?
    jae .Ldone

.Lscalar_loop:
    movsd (%rsi, %rcx, 8), %xmm1     # load x[i]
    mulsd %xmm0, %xmm1               # multiply by a (low lane)
    movsd %xmm1, (%rsi, %rcx, 8)     # store back
    incq %rcx
    cmpq %rdi, %rcx
    jb .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
.section .note.GNU-stack,"",@progbits
