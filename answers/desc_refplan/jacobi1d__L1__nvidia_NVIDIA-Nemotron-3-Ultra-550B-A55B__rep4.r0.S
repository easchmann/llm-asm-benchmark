.section .rodata
.align 32
three:  .double 3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    shl     $1, %rdi                # half-steps = 2 * tsteps

    # r8 = 1 + ((n-2) & -4)   (first index after the vectorizable region)
    mov     %rsi, %r8
    sub     $2, %r8
    and     $-4, %r8
    add     $1, %r8

    # r9 = n - 1  (end of interior, exclusive for scalar loop)
    mov     %rsi, %r9
    dec     %r9

    # ymm2 = 3.0 broadcast to four lanes
    vbroadcastsd three(%rip), %ymm2

.Lhalf_step:
    # Vector loop: i = 1, 5, 9, ... while i < r8
    mov     $1, %rax
.Lvec_loop:
    cmp     %r8, %rax
    jge     .Lscalar_loop

    # load A[i-1 .. i+2], A[i .. i+3], A[i+1 .. i+4]
    vmovupd -8(%rdx,%rax,8), %ymm0      # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1        # src[i .. i+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rdx,%rax,8), %ymm1       # src[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0         # divide by 3.0
    vmovupd %ymm0, (%rcx,%rax,8)        # store to dst[i .. i+3]

    add     $4, %rax
    jmp     .Lvec_loop

.Lscalar_loop:
    # Scalar loop: while i < n-1
    cmp     %r9, %rax
    jge     .Lhalf_step_done

    vmovsd  -8(%rdx,%rax,8), %xmm0      # src[i-1]
    vaddsd  (%rdx,%rax,8), %xmm0, %xmm0 # + src[i]
    vaddsd  8(%rdx,%rax,8), %xmm0, %xmm0 # + src[i+1]
    vdivsd  %xmm2, %xmm0, %xmm0         # / 3.0 (xmm2 holds 3.0 from broadcast)
    vmovsd  %xmm0, (%rcx,%rax,8)        # dst[i]

    inc     %rax
    jmp     .Lscalar_loop

.Lhalf_step_done:
    # swap source and destination pointers
    xchg    %rdx, %rcx

    dec     %rdi
    jnz     .Lhalf_step

    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
