    .section .rodata
.Lconst3_ymm:
    .quad 0x4008000000000000, 0x4008000000000000, 0x4008000000000000, 0x4008000000000000

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    # rdi = 2 * tsteps (half-steps)
    leaq    rdi, [rdi + rdi]

    # r9 = n - 1
    leaq    r9, [rsi - 1]

    # r8 = 1 + ((n-2) & -4)
    movq    rax, rsi
    subq    $2, rax
    andq    $-4, rax
    leaq    r8, [rax + 1]

    # Load 3.0 broadcast to 4 lanes in ymm2
    vmovapd ymm2, .Lconst3_ymm(%rip)

    .Lhalfstep_loop:
    cmpq    $0, rdi
    jle     .Ldone

    # rax = i, start at 1
    movq    rax, $1

    # Vector loop: while rax < r8
    cmpq    r8, rax
    jge     .Lscalar_loop

    .Lvec_loop:
    # src = rdx, dst = rcx, i = rax
    # Load src[i-1..i+2], src[i..i+3], src[i+1..i+4]
    vmovupd ymm0, [rdx + rax*8 - 8]
    vmovupd ymm1, [rdx + rax*8]
    vmovupd ymm3, [rdx + rax*8 + 8]

    # Sum and divide by 3.0
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm3
    vdivpd  ymm0, ymm0, ymm2

    # Store to dst[i..i+3]
    vmovupd [rcx + rax*8], ymm0

    addq    $4, rax
    cmpq    r8, rax
    jl      .Lvec_loop

    .Lscalar_loop:
    # while rax < r9 (i.e., rax <= n-2, since r9 = n-1)
    cmpq    r9, rax
    jge     .Lend_halfstep

    .Lscalar_iter:
    # dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    # src = rdx, dst = rcx, i = rax
    movsd   xmm0, [rdx + rax*8 - 8]
    movsd   xmm1, [rdx + rax*8]
    movsd   xmm3, [rdx + rax*8 + 8]

    addsd   xmm0, xmm1
    addsd   xmm0, xmm3
    divsd   xmm0, .Lconst3_ymm(%rip)

    movsd   [rcx + rax*8], xmm0

    incq    rax
    cmpq    r9, rax
    jl      .Lscalar_iter

    .Lend_halfstep:
    # Swap rdx and rcx
    xchg    rdx, rcx

    decq    rdi
    jmp     .Lhalfstep_loop

    .Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
