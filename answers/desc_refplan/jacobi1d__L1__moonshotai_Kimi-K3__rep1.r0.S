/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V: rdi = tsteps, rsi = n, rdx = A, rcx = B.
 *
 * The two inner loops of one time step are both the same stencil
 * dst[i] = (src[i-1] + src[i] + src[i+1]) / 3 over i = 1 .. n-2,
 * so they are treated as 2*tsteps identical half-steps: each half-step
 * reads from rdx, writes to rcx, then the pointers are swapped
 * (first A -> B, then B -> A, and so on).
 *
 * Register use (all caller-saved, nothing is spilled):
 *   rdi  = remaining half-steps (2 * tsteps)
 *   rsi  = n
 *   rdx  = source array
 *   rcx  = destination array
 *   rax  = i
 *   r8   = 1 + ((n - 2) & -4): end (exclusive) of the vector loop
 *   r9   = n - 1:              end (exclusive) of the scalar loop
 *   ymm2 = 3.0 broadcast to four lanes
 *   ymm0/ymm1 = temporaries
 *
 * Only elements 1 .. n-2 are ever written; the largest index read is
 * n-1, so all accesses stay in bounds.  Loads/stores are unaligned.
 */
    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    addq    %rdi, %rdi              # half-steps = 2 * tsteps  (>= 2)
    leaq    -1(%rsi), %r9           # r9 = n - 1
    leaq    -2(%rsi), %r8
    andq    $-4, %r8
    addq    $1, %r8                 # r8 = 1 + ((n - 2) & -4)

    vbroadcastsd .LC0(%rip), %ymm2  # ymm2 = {3.0, 3.0, 3.0, 3.0}

    .p2align 4
.Lhalfstep:                         # read from rdx, write to rcx
    movl    $1, %eax                # i = 1

    .p2align 4
.Lvector:                           # 4 interior elements per iteration
    cmpq    %r8, %rax
    jge     .Lscalar
    vmovupd -8(%rdx,%rax,8), %ymm1  # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm0    # src[i   .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1   # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)    # dst[i .. i+3]
    addq    $4, %rax
    jmp     .Lvector

    .p2align 4
.Lscalar:                           # remaining < 4 interior elements
    cmpq    %r9, %rax
    jge     .Lswap
    vmovsd  -8(%rdx,%rax,8), %xmm0  # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0     # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0    # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rax,8)    # dst[i]
    addq    $1, %rax
    jmp     .Lscalar

.Lswap:
    xchgq   %rdx, %rcx              # destination becomes next source
    subq    $1, %rdi
    jnz     .Lhalfstep

    vzeroupper
    ret
    .size   jacobi1d, .-jacobi1d

    .section .rodata.cst8, "aM", @progbits, 8
    .align 8
.LC0:
    .double 3.0
