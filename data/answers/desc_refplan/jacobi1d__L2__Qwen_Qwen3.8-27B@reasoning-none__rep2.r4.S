    .text
    .globl jacobi1d
    .type  jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi1d:
    # rdi = 2 * tsteps (number of half-steps)
    leaq   rdi, (rdi, rdi, 1)

    # r8 = 1 + ((n - 2) & -4)  -- end of vector region (exclusive)
    mov    r8, rsi
    sub    r8, $2               # n - 2
    and    r8, $-4              # (n-2) & -4
    inc    r8                   # 1 + ((n-2) & -4)

    # r9 = n - 1 (exclusive end for scalar loop over interior indices)
    mov    r9, rsi
    dec    r9                   # r9 = n - 1

    # Load 3.0 broadcast into ymm2
    vmovapd ymm2, .Lconst_3.0(%rip)

.Lhalf_step:
    test   rdi, rdi
    jle    .Ldone

    # Vector part: i = 1, 5, 9, ... while i < r8
    # rax = i (index), using 8*i as byte offset

    # Vector loop
    mov    rax, $1              # i = 1
    cmp    rax, r8
    jge    .Lvec_done

.Lvec_loop:
    # Compute 8*i in r10
    mov    r10, rax
    shl    r10, $3              # r10 = 8*i

    # Load three vectors
    vmovupd ymm0, -8(rdx, r10, 1)   # src[i-1 .. i+2]
    vmovupd ymm1, (rdx, r10, 1)     # src[i   .. i+3]
    vmovupd ymm3, 8(rdx, r10, 1)    # src[i+1 .. i+4]

    # Sum
    vaddpd ymm0, ymm0, ymm1
    vaddpd ymm0, ymm0, ymm3

    # Divide by 3.0
    vdivpd ymm0, ymm0, ymm2

    # Store to dst[i .. i+3]
    vmovupd (rcx, r10, 1), ymm0

    # Next i
    add    rax, $4
    cmp    rax, r8
    jl     .Lvec_loop

.Lvec_done:
    # Scalar loop: i from rax to r9-1 (inclusive), i.e., while i < r9
    # After vector loop, rax >= r8. If no vector iterations, rax = 1.
    # We need to process i from rax to r9-1.
    cmp    rax, r9
    jge    .Lscalar_done

.Lscalar_loop:
    mov    r10, rax
    shl    r10, $3              # r10 = 8*i

    movsd  xmm0, -8(rdx, r10, 1)
    movsd  xmm1, (rdx, r10, 1)
    addsd  xmm0, xmm1
    movsd  xmm1, 8(rdx, r10, 1)
    addsd  xmm0, xmm1
    divsd  xmm0, .Lconst_3.0(%rip)
    movsd  (rcx, r10, 1), xmm0

    inc    rax
    cmp    rax, r9
    jl     .Lscalar_loop

.Lscalar_done:
    # Swap src and dst
    xchg   rdx, rcx

    # Decrement half-steps
    dec    rdi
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
