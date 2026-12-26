# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# for (long t = 0; t < tsteps; t++) {
#     for (long i = 1; i < n - 1; i++)
#         B[i] = (A[i - 1] + A[i] + A[i + 1]) / 3.0;
#     for (long i = 1; i < n - 1; i++)
#         A[i] = (B[i - 1] + B[i] + B[i + 1]) / 3.0;
# }
#
# Implementation: each half-step computes dst[i] from src[i-1..i+1]
# for i = 1 .. n-2, where (src,dst) is (A,B) on odd half-steps and
# (B,A) on even ones; the two pointers are swapped between half-steps.
# The vector part handles i = 1 .. ((n-2) & -4) in blocks of 4, the
# scalar part handles the remainder. Only caller-saved registers used.

    .section .rodata
    .balign 32
.Lthree:
    .double 3.0
    .double 3.0
    .double 3.0
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A (src), rcx = B (dst)
    addq %rdi, %rdi             # rdi = 2 * tsteps (number of half-steps)
    leaq -2(%rsi), %rax
    andq $-4, %rax
    leaq 1(%rax), %r8           # r8 = 1 + ((n - 2) & -4): end of vector part
    leaq -1(%rsi), %r9          # r9 = n - 1: end of interior
    vbroadcastsd .Lthree(%rip), %ymm2   # ymm2 = {3.0, 3.0, 3.0, 3.0}

.Lhalf:
    testq %rdi, %rdi
    je .Ldone

    # --- vector part: i = 1 .. r8-1, step 4 ---
    movq $1, %rax               # rax = i
.Lvec:
    cmpq %r8, %rax
    jge .Lscal
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1        # src[i   .. i+3]
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1       # src[i+1 .. i+4]
    vaddpd %ymm1, %ymm0, %ymm0
    vdivpd %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)        # dst[i .. i+3]
    addq $4, %rax
    jmp .Lvec

    # --- scalar remainder: i .. n-2 ---
.Lscal:
    cmpq %r9, %rax
    jge .Lswap
    vmovsd -8(%rdx,%rax,8), %xmm0       # src[i-1]
    vmovsd (%rdx,%rax,8), %xmm1         # src[i]
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rdx,%rax,8), %xmm1        # src[i+1]
    vaddsd %xmm1, %xmm0, %xmm0
    vdivsd %xmm2, %xmm0, %xmm0
    vmovsd %xmm0, (%rcx,%rax,8)         # dst[i]
    incq %rax
    jmp .Lscal

.Lswap:
    xchgq %rdx, %rcx            # swap source and destination
    decq %rdi
    jmp .Lhalf

.Ldone:
    vzeroupper
    ret
    .size jacobi1d, . - jacobi1d
