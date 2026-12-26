    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* Constant used for division by 3 */
    .section .rodata
    .align 32
.LC0:
    .double 3.0, 3.0, 3.0, 3.0

    .text

jacobi1d:
    # tsteps in rdi, n in rsi, A in rdx, B in rcx
    # compute 2*tsteps in rdi
    add %rdi, %rdi            # rdi = 2 * tsteps (number of half-steps)

    # Load 3.0 into ymm2
    vbroadcastsd .LC0(%rip), %ymm2

    # r8 = 1 + ((n - 2) & -4)  (end of vector loop, exclusive)
    leaq -2(%rsi), %rax       # n - 2
    andq $-4, %rax            # align down to multiple of 4
    leaq 1(%rax), %r8         # 1 + ((n-2) & -4)

    # r9 = n - 1               (end index of interior, exclusive)
    leaq -1(%rsi), %r9

.Lloop_halfsteps:
    test %rdi, %rdi
    jz .Ldone

    # Vector loop: i from 1 to r8-1 step 4
    xor %rax, %rax
    inc %rax                  # i = 1

    cmpq %r8, %rax
    jge .Lscalar_loop

.Lvector_loop:
    # load src[i-1..i+2] = src + 8*(i-1)
    movq %rdx, %r10
    leaq -8(%rdx), %r11
    movq %rdx, %r12
    leaq 8(%rdx), %r13

    # Use temporary to get addresses? We'll compute directly.
    # We will load three consecutive vectors:
    # v0 = src[i-1..i+2] at address src + 8*i - 8
    # v1 = src[i..i+3]   at address src + 8*i
    # v2 = src[i+1..i+4] at address src + 8*i + 8

    leaq -8(%rdx,%rax,8), %r10   # src + 8*i - 8
    vmovupd (%r10), %ymm0

    leaq (%rdx,%rax,8), %r10     # src + 8*i
    vmovupd (%r10), %ymm1

    # add v1 to v0
    vaddpd %ymm1, %ymm0, %ymm0

    leaq 8(%rdx,%rax,8), %r10    # src + 8*i + 8
    vmovupd (%r10), %ymm1

    # add v2
    vaddpd %ymm1, %ymm0, %ymm0

    # divide by 3.0
    vdivpd %ymm2, %ymm0, %ymm0

    # store to dst + 8*i
    leaq (%rcx,%rax,8), %r10
    vmovupd %ymm0, (%r10)

    addq $4, %rax               # i += 4
    cmpq %r8, %rax
    jl .Lvector_loop

.Lscalar_loop:
    cmpq %r9, %rax
    jge .Lswap_and_next

    # scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
    movsd -8(%rdx,%rax,8), %xmm0   # src[i-1]
    addsd    (%rdx,%rax,8), %xmm0   # + src[i]
    addsd    8(%rdx,%rax,8), %xmm0   # + src[i+1]
    divsd %xmm2, %xmm0             # / 3.0 (low part of ymm2 gives 3.0)
    movsd %xmm0, (%rcx,%rax,8)

    inc %rax
    jmp .Lscalar_loop

.Lswap_and_next:
    # swap pointers rdx and rcx
    xchg %rdx, %rcx
    dec %rdi
    jmp .Lloop_halfsteps

.Ldone:
    vzeroupper
    ret
    .size jacobi1d, .-jacobi1d
