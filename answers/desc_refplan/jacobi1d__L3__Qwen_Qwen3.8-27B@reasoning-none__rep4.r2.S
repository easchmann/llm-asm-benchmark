    .section .rodata
.Lconst3_ymm:
    .long 0x40080000, 0x40080000, 0x40080000, 0x40080000
    .long 0x40080000, 0x40080000, 0x40080000, 0x40080000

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
    mov     rax, rsi
    sub     rax, 2
    and     rax, -4
    lea     r8, [rax + 1]

    # Load 3.0 broadcast to 4 lanes in ymm2
    vmovapd ymm2, .Lconst3_ymm(%rip)

    .Lhalfstep_loop:
    cmp     rdi, 0
    jle     .Ldone

    # rax = i, start at 1
    mov     rax, 1

    # Vector loop: while rax < r8
    cmp     rax, r8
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

    add     rax, 4
    cmp     rax, r8
    jl      .Lvec_loop

    .Lscalar_loop:
    # while rax < r9 (i.e., rax <= n-2, since r9 = n-1)
    cmp     rax, r9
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

    inc     rax
    cmp     rax, r9
    jl      .Lscalar_iter

    .Lend_halfstep:
    # Swap rdx and rcx
    xchg    rdx, rcx

    dec     rdi
    jmp     .Lhalfstep_loop

    .Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
