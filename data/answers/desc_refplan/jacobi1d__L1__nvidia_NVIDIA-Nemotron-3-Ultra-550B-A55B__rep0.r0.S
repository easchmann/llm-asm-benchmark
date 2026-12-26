.section .rodata
.align 32
three: .double 3.0

.text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    imul    $2, %rdi              # half-steps = 2 * tsteps
    mov     %rsi, %r9
    dec     %r9                   # r9 = n - 1 (scalar loop limit)

    # compute vector loop limit r8 = 1 + ((n - 2) & -4)
    mov     %rsi, %rax
    sub     $2, %rax              # n - 2
    and     $-4, %rax             # align down to multiple of 4
    add     $1, %rax              # +1
    mov     %rax, %r8             # r8 = vector loop limit

    vbroadcastsd three(%rip), %ymm2   # ymm2 = 3.0

.Lhalfstep:
    mov     $1, %rax              # i = 1

.Lvec:
    cmp     %r8, %rax
    jge     .Lscalar

    # Load src[i-1], src[i], src[i+1]
    vmovupd -8(%rdx,%rax,8), %ymm0   # src[i-1 .. i+2]
    vmovupd (%rdx,%rax,8), %ymm1     # src[i .. i+3]
    vmovupd 8(%rdx,%rax,8), %ymm3    # src[i+1 .. i+4]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vdivpd  %ymm2, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rax,8)

    add     $4, %rax
    jmp     .Lvec

.Lscalar:
    cmp     %r9, %rax
    jge     .Lhalfstep_done

    movsd   -8(%rdx,%rax,8), %xmm0
    addsd   (%rdx,%rax,8), %xmm0
    addsd   8(%rdx,%rax,8), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)

    inc     %rax
    jmp     .Lscalar

.Lhalfstep_done:
    xchg    %rdx, %rcx            # swap src and dst
    dec     %rdi
    jnz     .Lhalfstep

    vzeroupper
    ret

.size jacobi1d, .-jacobi1d
