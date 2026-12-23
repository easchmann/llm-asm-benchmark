.text
.globl jacobi1d
.type jacobi1d, @function

.section .rodata
.align 8
.Lthree3:
    .double 3.0, 3.0, 3.0, 3.0
.Lthree1:
    .double 3.0

.text
jacobi1d:
    # tsteps in rdi, n in rsi, A in rdx, B in rcx
    # rdi = 2 * tsteps (half-steps)
    shlq $1, %rdi

    # r8 = 1 + ((n - 2) & -4)
    movq %rsi, %rax
    subq $2, %rax
    andq $-4, %rax
    leaq 1(%rax), %r8

    # r9 = n - 1
    movq %rsi, %r9
    subq $1, %r9

    # ymm2 = broadcast 3.0
    vmovapd .Lthree3(%rip), %ymm2

    # If no half-steps, just return
    testq %rdi, %rdi
    jz .Ldone

.Lhalfstep_loop:
    # Vector part
    movl $1, %eax
    cmpl %eax, %r8d
    jge .Lscalar_start

.Lvec_loop:
    # r10 = 8 * rax
    movq %rax, %r10
    shlq $3, %r10

    # Load src[i-1..i+2] from rdx + 8*i - 8
    # Load src[i..i+3]   from rdx + 8*i
    # Load src[i+1..i+4] from rdx + 8*i + 8
    vmovupd -8(%rdx, %r10), %ymm0    # src[i-1..i+2]
    vmovupd (%rdx, %r10), %ymm1      # src[i..i+3]
    vmovupd 8(%rdx, %r10), %ymm3     # src[i+1..i+4]

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0

    vmovupd %ymm0, (%rcx, %r10)      # store to dst + 8*i

    addl $4, %eax
    cmpl %eax, %r8d
    jl .Lvec_loop

.Lscalar_start:
    # rax is now >= 1, proceed to scalar if rax < r9
    cmpl %eax, %r9d
    jge .Lswap

.Lscalar_loop:
    movq %rax, %r10
    shlq $3, %r10                      # r10 = 8*i

    vmovsd -8(%rdx, %r10), %xmm0     # src[i-1]
    vmovsd (%rdx, %r10), %xmm1       # src[i]
    vmovsd 8(%rdx, %r10), %xmm3      # src[i+1]

    vaddsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm3, %xmm0, %xmm0
    vmovsd .Lthree1(%rip), %xmm1
    vdivsd %xmm1, %xmm0, %xmm0

    vmovsd %xmm0, (%rcx, %r10)

    addl $1, %eax
    cmpl %eax, %r9d
    jl .Lscalar_loop

.Lswap:
    xchgq %rdx, %rcx
    decq %rdi
    jnz .Lhalfstep_loop

.Ldone:
    vzeroupper
    ret
