    .globl nrm2
nrm2:
    // rdi = n, rsi = x
    vxorpd %ymm0, %ymm0, %ymm0      // accumulator (4 doubles)

    xorq %rcx, %rcx                  // index i = 0

    movq %rdi, %rdx
    andq $-4, %rdx                   // loop limit (n & ~3)
    testq %rdx, %rdx
    jz .Ltail                        // skip vector loop if n < 4

.Lvec:
    vmovupd (%rsi, %rcx, 8), %ymm1   // load 4 doubles
    vfmadd231pd %ymm1, %ymm1, %ymm0  // acc += x*x
    addq $4, %rcx
    cmpq %rdx, %rcx
    jb .Lvec

.Ltail:
    // horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd %xmm1, %xmm0, %xmm2       // xmm2 = partial sum so far

.Lchk:
    cmpq %rdi, %rcx
    jae .Ldone

.Lscalar:
    vmovsd (%rsi, %rcx, 8), %xmm1
    vfmadd231sd %xmm1, %xmm1, %xmm2
    incq %rcx
    cmpq %rdi, %rcx
    jb .Lscalar

.Ldone:
    vsqrtsd %xmm2, %xmm2, %xmm0
    vzeroupper
    ret
