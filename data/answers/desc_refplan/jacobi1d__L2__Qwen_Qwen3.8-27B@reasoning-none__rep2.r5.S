    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi1d:
    # rdi = 2 * tsteps (number of half-steps)
    leaq   (%rdi, %rdi), %rdi

    # r8 = 1 + ((n - 2) & -4)  -- end of vector region (exclusive)
    movq   %rsi, %r8
    subq   $2, %r8               # n - 2
    andq   $-4, %r8              # (n-2) & -4
    incq   %r8                   # 1 + ((n-2) & -4)

    # r9 = n - 1 (exclusive end for scalar loop over interior indices)
    movq   %rsi, %r9
    decq   %r9                   # r9 = n - 1

    # Load 3.0 broadcast into ymm2
    vmovapd .Lconst_3.0(%rip), %ymm2

.Lhalf_step:
    testq  %rdi, %rdi
    jle    .Ldone

    # Vector part: i = 1, 5, 9, ... while i < r8
    # rax = i (index), using 8*i as byte offset

    # Vector loop
    movq   $1, %rax              # i = 1
    cmpq   %rax, %r8
    jge    .Lvec_done

.Lvec_loop:
    # Compute 8*i in r10
    movq   %rax, %r10
    salq   $3, %r10              # r10 = 8*i

    # Load three vectors
    vmovupd -8(%rdx, %r10), %ymm0   # src[i-1 .. i+2]
    vmovupd (%rdx, %r10), %ymm1     # src[i   .. i+3]
    vmovupd 8(%rdx, %r10), %ymm3    # src[i+1 .. i+4]

    # Sum
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0

    # Divide by 3.0
    vdivpd %ymm2, %ymm0, %ymm0

    # Store to dst[i .. i+3]
    vmovupd %ymm0, (%rcx, %r10)

    # Next i
    addq   $4, %rax
    cmpq   %rax, %r8
    jl     .Lvec_loop

.Lvec_done:
    # Scalar loop: i from rax to r9-1 (inclusive), i.e., while i < r9
    # After vector loop, rax >= r8. If no vector iterations, rax = 1.
    # We need to process i from rax to r9-1.
    cmpq   %rax, %r9
    jge    .Lscalar_done

.Lscalar_loop:
    movq   %rax, %r10
    salq   $3, %r10              # r10 = 8*i

    movsd  -8(%rdx, %r10), %xmm0
    movsd  (%rdx, %r10), %xmm1
    addsd  %xmm1, %xmm0
    movsd  8(%rdx, %r10), %xmm1
    addsd  %xmm1, %xmm0
    divsd  .Lconst_3.0(%rip), %xmm0
    movsd  %xmm0, (%rcx, %r10)

    incq   %rax
    cmpq   %rax, %r9
    jl     .Lscalar_loop

.Lscalar_done:
    # Swap src and dst
    xchgq  %rdx, %rcx

    # Decrement half-steps
    decq   %rdi
    jmp    .Lhalf_step

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 16
.Lconst_3.0:
    .doubles 3.0, 3.0, 3.0, 3.0
    .size    .Lconst_3.0, 32

    .section .note.GNU-stack,"",@progbits
