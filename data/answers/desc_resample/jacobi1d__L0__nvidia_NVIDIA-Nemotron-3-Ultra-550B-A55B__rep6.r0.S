.section .text
.globl jacobi1d
.type jacobi1d, @function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    testq   %rdi, %rdi
    jle     .Lend

    # Precompute constants
    movq    $0x3fd5555555555555, %rax        # 1.0/3.0 as double
    vmovq   %rax, %xmm4
    vbroadcastsd %xmm4, %ymm4                # ymm4 = [1/3, 1/3, 1/3, 1/3]

    # Compute loop bounds
    movq    %rsi, %r9
    subq    $5, %r9                          # r9 = n-5 (last vector start index)
    movq    %rsi, %r10
    subq    $2, %r10                         # r10 = n-2 (last index to update)

.Louter_loop:
    # ---------------------------------------------------------
    # First kernel: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
    # ---------------------------------------------------------
    movq    $1, %r8                          # i = 1
    cmpq    %r9, %r8
    jg      .Lrem_B                          # skip vector loop if n < 6

.Lvec_loop_B:
    # Load A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd -8(%rdx, %r8, 8), %ymm0          # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd (%rdx, %r8, 8), %ymm1            # A[i], A[i+1], A[i+2], A[i+3]
    vmovupd 8(%rdx, %r8, 8), %ymm2           # A[i+1], A[i+2], A[i+3], A[i+4]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0              # divide by 3
    vmovupd %ymm0, (%rcx, %r8, 8)            # store to B[i..i+3]

    addq    $4, %r8
    cmpq    %r9, %r8
    jle     .Lvec_loop_B

.Lrem_B:
    cmpq    %r10, %r8
    jg      .Ldone_B

.Lrem_loop_B:
    vmovsd  -8(%rdx, %r8, 8), %xmm0          # A[i-1]
    vaddsd  (%rdx, %r8, 8), %xmm0, %xmm0     # + A[i]
    vaddsd  8(%rdx, %r8, 8), %xmm0, %xmm0    # + A[i+1]
    vmulsd  %xmm4, %xmm0, %xmm0              # * 1/3
    vmovsd  %xmm0, (%rcx, %r8, 8)            # B[i]
    incq    %r8
    cmpq    %r10, %r8
    jle     .Lrem_loop_B

.Ldone_B:
    # ---------------------------------------------------------
    # Second kernel: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
    # ---------------------------------------------------------
    movq    $1, %r8
    cmpq    %r9, %r8
    jg      .Lrem_A

.Lvec_loop_A:
    vmovupd -8(%rcx, %r8, 8), %ymm0          # B[i-1..i+2]
    vmovupd (%rcx, %r8, 8), %ymm1            # B[i..i+3]
    vmovupd 8(%rcx, %r8, 8), %ymm2           # B[i+1..i+4]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx, %r8, 8)            # store to A[i..i+3]

    addq    $4, %r8
    cmpq    %r9, %r8
    jle     .Lvec_loop_A

.Lrem_A:
    cmpq    %r10, %r8
    jg      .Ldone_A

.Lrem_loop_A:
    vmovsd  -8(%rcx, %r8, 8), %xmm0          # B[i-1]
    vaddsd  (%rcx, %r8, 8), %xmm0, %xmm0     # + B[i]
    vaddsd  8(%rcx, %r8, 8), %xmm0, %xmm0    # + B[i+1]
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx, %r8, 8)            # A[i]
    incq    %r8
    cmpq    %r10, %r8
    jle     .Lrem_loop_A

.Ldone_A:
    decq    %rdi
    jne     .Louter_loop

.Lend:
    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
