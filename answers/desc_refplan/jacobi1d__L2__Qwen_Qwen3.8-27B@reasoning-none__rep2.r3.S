    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi1d:
    # rdi = 2 * tsteps (number of half-steps)
    leaq   rdi, [rdi + rdi]

    # r8 = 1 + ((n - 2) & -4)  -- end of vector region (exclusive)
    movq   r8, rsi
    subq   $2, r8               # n - 2
    andq   $-4, r8              # (n-2) & -4
    incq   r8                   # 1 + ((n-2) & -4)

    # r9 = n - 1 (exclusive end for scalar loop over interior indices)
    movq   r9, rsi
    decq   r9                   # r9 = n - 1

    # Load 3.0 broadcast into ymm2
    vmovapd ymm2, [rip + .Lconst_3.0]

.Lhalf_step:
    testq  rdi, rdi
    jle    .Ldone

    # Vector part: i = 1, 5, 9, ... while i < r8
    # rax = i (index), using 8*i as byte offset

    # Vector loop
    movq   $1, rax              # i = 1
    cmpq   rax, r8
    jge    .Lvec_done

.Lvec_loop:
    # Compute 8*i in r10
    movq   r10, rax
    shlq   $3, r10              # r10 = 8*i

    # Load three vectors
    vmovupd ymm0, [rdx + r10 - 8]   # src[i-1 .. i+2]
    vmovupd ymm1, [rdx + r10]       # src[i   .. i+3]
    vmovupd ymm3, [rdx + r10 + 8]   # src[i+1 .. i+4]

    # Sum
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm3

    # Divide by 3.0
    vdivpd ymm0, ymm0, ymm2

    # Store to dst[i .. i+3]
    vmovupd [rcx + r10], ymm0

    # Next i
    addq   $4, rax
    cmpq   rax, r8
    jl     .Lvec_loop

.Lvec_done:
    # Scalar loop: i from rax to r9-1 (inclusive), i.e., while i < r9
    # After vector loop, rax >= r8. If no vector iterations, rax = 1.
    # We need to process i from rax to r9-1.
    cmpq   rax, r9
    jge    .Lscalar_done

.Lscalar_loop:
    movq   r10, rax
    shlq   $3, r10              # r10 = 8*i

    movsd  xmm0, [rdx + r10 - 8]
    movsd  xmm1, [rdx + r10]
    addsd  xmm0, xmm0, xmm1
    movsd  xmm1, [rdx + r10 + 8]
    addsd  xmm0, xmm0, xmm1
    divsd  xmm0, [rip + .Lconst_3.0]
    movsd  [rcx + r10], xmm0

    incq   rax
    cmpq   rax, r9
    jl     .Lscalar_loop

.Lscalar_done:
    # Swap src and dst
    xchg   rdx, rcx

    # Decrement half-steps
    decq   rdi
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
