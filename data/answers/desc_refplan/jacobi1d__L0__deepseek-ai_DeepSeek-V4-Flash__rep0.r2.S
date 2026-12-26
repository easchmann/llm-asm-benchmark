    .text
    .globl jacobi1d

# void jacobi1d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
    # Convert tsteps to 2*tsteps (number of half-steps)
    add     %rdi, %rdi               # rdi = 2*tsteps

    # Load 3.0 constant for AVX
    vbroadcastsd    .Lthree(%rip), %ymm2

    # Prepare loop bounds
    # r8 = 1 + ((n - 2) & -4)  — vector end
    mov     %rsi, %r8
    sub     $2, %r8                 # n - 2
    and     $-4, %r8                # align down to multiple of 4
    add     $1, %r8                 # +1 → start of scalar part

    # r9 = n - 1  (end for scalar loop)
    lea     -1(%rsi), %r9

.Lhalf_loop:
    test    %rdi, %rdi
    jz      .Ldone

    # Vector part: i from 1 to r8-1, step 4
    mov     $1, %rax                # i = 1
    cmpq    %r8, %rax
    jge     .Lscalar

.Lvector:
    # Load three overlapping vectors
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1 .. i+2]
    vmovupd   (%rdx,%rax,8), %ymm1      # src[i   .. i+3]
    vaddpd   %ymm1, %ymm0, %ymm0
    vmovupd  8(%rdx,%rax,8), %ymm1      # src[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm0
    vdivpd   %ymm2, %ymm0, %ymm0
    vmovupd  %ymm0, (%rcx,%rax,8)        # dst[i .. i+3]

    add     $4, %rax
    cmpq    %r8, %rax
    jl      .Lvector

.Lscalar:
    # Scalar part: i from r8 to n-2
    mov     %r8, %rax
    cmpq    %r9, %rax
    jge     .Lswap

.Lscalar_loop:
    movsd   -8(%rdx,%rax,8), %xmm0   # src[i-1]
    addsd     (%rdx,%rax,8), %xmm0   # + src[i]
    addsd    8(%rdx,%rax,8), %xmm0   # + src[i+1]
    divsd   %xmm2, %xmm0             # / 3.0
    movsd   %xmm0, (%rcx,%rax,8)     # dst[i]

    inc     %rax
    cmpq    %r9, %rax
    jl      .Lscalar_loop

.Lswap:
    # Swap A and B pointers
    xchg    %rdx, %rcx
    dec     %rdi
    jmp     .Lhalf_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .text
    .size   jacobi1d, . - jacobi1d
