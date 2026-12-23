    .text
    .globl jacobi1d
    .type jacobi1d, @function

    .section .rodata
    .align 32
.LC0:
    .double 3.0, 3.0, 3.0, 3.0

    .text
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # We'll do 2*tsteps half-steps.

    shlq $1, %rdi              # rdi = 2 * tsteps

    # Load 3.0 constant (both scalar and vector parts)
    vmovapd .LC0(%rip), %ymm2   # ymm2 = [3.0, 3.0, 3.0, 3.0]

    # r8 = 1 + ((n-2) & -4)  -> vector end index (inclusive: i < r8)
    leaq -2(%rsi), %rax        # n-2
    andq $-4, %rax             # (n-2) & ~3
    leaq 1(%rax), %r8          # r8 = 1 + ((n-2) & -4)

    # r9 = n-1  (scalar end index)
    leaq -1(%rsi), %r9

    # If r8 <= 1, skip vector entirely
    cmpq $1, %r8
    jle .Lscalar_only

.Lloop_steps:
    # Do one half-step: read from rdx, write to rcx
    # Vector segment
    movq $1, %rax              # i = 1
    cmpq %r8, %rax
    jge .Lscalar_start

.Lvector:
    # Load src[i-1] .. src[i+4] (we use three overlapping loads)
    # i in rax; addresses: src + 8*i - 8, src + 8*i, src + 8*i + 8
    vmovupd -8(%rdx,%rax,8), %ymm0   # ymm0 = src[i-1..i+2]
    vmovupd (%rdx,%rax,8), %ymm1      # ymm1 = src[i..i+3]
    vaddpd %ymm0, %ymm1, %ymm0        # ymm0 = src[i-1]+src[i], etc
    vmovupd 8(%rdx,%rax,8), %ymm1     # ymm1 = src[i+1..i+4]
    vaddpd %ymm0, %ymm1, %ymm0        # ymm0 = src[i-1]+src[i]+src[i+1] for 4 lanes
    vdivpd %ymm2, %ymm0, %ymm0        # divide by 3.0
    vmovupd %ymm0, (%rcx,%rax,8)      # store dst[i..i+3]

    addq $4, %rax
    cmpq %r8, %rax
    jl .Lvector

.Lscalar_start:
    cmpq %r9, %rax
    jge .Lstep_done
    jmp .Lscalar

.Lscalar_only:
    movq $1, %rax
    cmpq %r9, %rax
    jge .Lstep_done

.Lscalar:
    # Scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    movsd -8(%rdx,%rax,8), %xmm0   # src[i-1]
    addsd (%rdx,%rax,8), %xmm0      # + src[i]
    addsd 8(%rdx,%rax,8), %xmm0     # + src[i+1]
    divsd %xmm2, %xmm0              # /3.0  (xmm2 low contains 3.0)
    movsd %xmm0, (%rcx,%rax,8)      # store

    incq %rax
    cmpq %r9, %rax
    jl .Lscalar

.Lstep_done:
    # Swap rdx and rcx
    xchgq %rdx, %rcx

    decq %rdi
    jg .Lloop_steps

    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
