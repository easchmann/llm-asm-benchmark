    .section .rodata
    .align 8
.L_third:
    .double 0.3333333333333333333

    .text
    .globl jacobi1d
    .type jacobi1d, @function

jacobi1d:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # save arguments
    mov    %rdi, %r12        # tsteps
    mov    %rsi, %r13        # n
    mov    %rdx, %r14        # A
    mov    %rcx, %r15        # B

    # ninter = n - 2
    mov    %r13, %r8
    sub    $2, %r8

    # broadcast 1/3 into ymm5 and xmm5
    vbroadcastsd .L_third(%rip), %ymm5

    # if tsteps == 0, return (though tsteps >= 1)
    test   %r12, %r12
    jz     .L_done

.L_tloop:
    # ---------- update B ----------
    # vector loop if ninter >= 4
    mov    %r8, %rax
    shr    $2, %rax           # vec_count = ninter / 4
    test   %rax, %rax
    jz     .L_B_scalar_all

    mov    $1, %rcx           # i = 1
    mov    %rax, %r9          # loop counter

.L_B_vecloop:
    lea    (%r14,%rcx,8), %rdx    # A + i*8
    vmovupd -8(%rdx), %ymm0       # A[i-1 .. i+2]
    vmovupd   (%rdx), %ymm1       # A[i   .. i+3]
    vmovupd  8(%rdx), %ymm2       # A[i+1 .. i+4]

    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm5, %ymm3, %ymm3

    lea    (%r15,%rcx,8), %rdx    # B + i*8
    vmovupd %ymm3, (%rdx)

    add    $4, %rcx
    dec    %r9
    jnz    .L_B_vecloop
    jmp    .L_B_scalar_start

.L_B_scalar_all:
    mov    $1, %rcx           # i = 1

.L_B_scalar_start:
    cmp    %r8, %rcx          # i <= ninter ?
    jg     .L_B_done

.L_B_scalar:
    lea    (%r14,%rcx,8), %rax
    vmovsd -8(%rax), %xmm0
    vmovsd   (%rax), %xmm1
    vmovsd  8(%rax), %xmm2
    vaddsd %xmm0, %xmm1, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmulsd %xmm5, %xmm3, %xmm3

    lea    (%r15,%rcx,8), %rdx
    vmovsd %xmm3, (%rdx)

    inc    %rcx
    cmp    %r8, %rcx
    jle    .L_B_scalar
.L_B_done:

    # ---------- update A ----------
    mov    %r8, %rax
    shr    $2, %rax
    test   %rax, %rax
    jz     .L_A_scalar_all

    mov    $1, %rcx
    mov    %rax, %r9

.L_A_vecloop:
    lea    (%r15,%rcx,8), %rdx    # B + i*8
    vmovupd -8(%rdx), %ymm0
    vmovupd   (%rdx), %ymm1
    vmovupd  8(%rdx), %ymm2

    vaddpd %ymm0, %ymm1, %ymm3
    vaddpd %ymm2, %ymm3, %ymm3
    vmulpd %ymm5, %ymm3, %ymm3

    lea    (%r14,%rcx,8), %rdx    # A + i*8
    vmovupd %ymm3, (%rdx)

    add    $4, %rcx
    dec    %r9
    jnz    .L_A_vecloop
    jmp    .L_A_scalar_start

.L_A_scalar_all:
    mov    $1, %rcx

.L_A_scalar_start:
    cmp    %r8, %rcx
    jg     .L_A_done

.L_A_scalar:
    lea    (%r15,%rcx,8), %rax
    vmovsd -8(%rax), %xmm0
    vmovsd   (%rax), %xmm1
    vmovsd  8(%rax), %xmm2
    vaddsd %xmm0, %xmm1, %xmm3
    vaddsd %xmm2, %xmm3, %xmm3
    vmulsd %xmm5, %xmm3, %xmm3

    lea    (%r14,%rcx,8), %rdx
    vmovsd %xmm3, (%rdx)

    inc    %rcx
    cmp    %r8, %rcx
    jle    .L_A_scalar
.L_A_done:

    dec    %r12
    jnz    .L_tloop

.L_done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size jacobi1d, . - jacobi1d
