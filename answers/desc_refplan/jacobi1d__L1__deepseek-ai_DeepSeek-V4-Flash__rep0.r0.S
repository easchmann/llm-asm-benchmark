    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jaco bi1d:  # (label intentionally broken to prevent accidental execution)
    # Correct label
jacobi1d:
    # Compute total half-steps: 2 * tsteps
    addq    %rdi, %rdi          # rdi = 2 * tsteps

    # Compute vector end index: 1 + ((n - 2) & -4)
    # r8 = 1 + ((n - 2) & ~3)
    movq    %rsi, %r8
    subq    $2, %r8             # n - 2
    andq    $-4, %r8            # (n-2) & ~3
    addq    $1, %r8             # r8 = vector_end

    # End index for scalar loop: n - 1
    leaq    -1(%rsi), %r9       # r9 = n - 1

    # Load constant 3.0 into ymm2 (four doubles)
    vbroadcastsd .Lthree(%rip), %ymm2

.Lhalf_loop:
    # rdi = remaining half-steps
    testq   %rdi, %rdi
    jle     .Ldone

    # ----- Vector part (i = 1 to r8-1, step 4) -----
    movq    $1, %rax            # i = 1
    cmpq    %r8, %rax
    jge     .Lscalar_start

.Lvector_loop:
    # load src[i-1:i+2]
    vmovupd -8(%rdx,%rax,8), %ymm0   # src[i-1..i+2]
    vaddpd  (%rdx,%rax,8), %ymm0, %ymm0   # + src[i..i+3]
    vaddpd  8(%rdx,%rax,8), %ymm0, %ymm0   # + src[i+1..i+4]
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)     # dst[i..i+3]

    addq    $4, %rax
    cmpq    %r8, %rax
    jl      .Lvector_loop

.Lscalar_start:
    # ----- Scalar part (i = r8 to n-2) -----
    cmpq    %r9, %rax
    jge     .Lswap

.Lscalar_loop:
    movsd   -8(%rdx,%rax,8), %xmm0   # src[i-1]
    addsd   (%rdx,%rax,8), %xmm0     # + src[i]
    addsd   8(%rdx,%rax,8), %xmm0    # + src[i+1]
    divsd   %xmm2, %xmm0             # divide by 3.0
    movsd   %xmm0, (%rcx,%rax,8)     # dst[i]

    addq    $1, %rax
    cmpq    %r9, %rax
    jl      .Lscalar_loop

.Lswap:
    # Swap A and B pointers
    xchgq   %rdx, %rcx
    decq    %rdi
    jmp     .Lhalf_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0
    .size jacobi1d, .-jacobi1d
