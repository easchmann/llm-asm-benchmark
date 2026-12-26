# scal.S
# void scal(long n, double a, double *x)
# x[i] *= a for all i in [0, n)

    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm1    # ymm1 = {a, a, a, a}
    
    # process 4 doubles at a time
    xorl %ecx, %ecx              # i = 0
    movq %rdi, %r8
    shrq $2, %r8                 # r8 = n / 4
    testq %r8, %r8
    jz .Lhandle_tail

.Lloop4:
    vmovupd (%rsi,%rcx,8), %ymm0
    vmulpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi,%rcx,8)
    addq $4, %rcx
    decq %r8
    jnz .Lloop4

.Lhandle_tail:
    # remaining elements: rcx is already at the 4-double boundary
    movq %rdi, %r8
    andq $3, %r8                 # r8 = n % 4
    testq %r8, %r8
    jz .Ldone

.Ltail_loop:
    movsd (%rsi,%rcx,8), %xmm0
    mulsd %xmm1, %xmm0           # xmm1 still holds a in low 64 bits? 
    # careful: xmm1 low 64 bits is a because ymm1 was broadcast
    movsd %xmm0, (%rsi,%rcx,8)
    incq %rcx
    decq %r8
    jnz .Ltail_loop

.Ldone:
    vzeroupper                   # clear AVX state
    ret

.size scal, .-scal
