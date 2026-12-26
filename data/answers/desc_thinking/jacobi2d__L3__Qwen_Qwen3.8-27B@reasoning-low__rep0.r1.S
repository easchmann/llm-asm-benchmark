    .section .rodata
    .align 8
.Lconst_02:
    .quad 0x3FC999999999999A    # double 0.2

    .text
    .globl jacobi2d
    .type jacobi2d, @function
    .p2align 4

jacobi2d:
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12           # r12 = tsteps
    mov    %rsi, %r13           # r13 = n
    mov    %rdx, %r14           # r14 = src (initially A)
    mov    %rcx, %r15           # r15 = dst (initially B)

    # row stride in bytes = n * 8
    mov    %r13, %rbx
    shl    $3, %rbx

    # broadcast 0.2 into all four YMM lanes
    vbroadcastsd .Lconst_02(%rip), %ymm15

    # total passes = 2 * tsteps
    lea    (%r12,%r12), %r12

.Louter:
    # set up row pointers (interior row i=1)
    mov    %r14, %r9             # r9  = src row 0  (above)
    lea    (%r14,%rbx), %r10     # r10 = src row 1  (current)
    lea    (%r14,%rbx,2), %r11   # r11 = src row 2  (below)
    lea    (%r15,%rbx), %rcx     # rcx = dst row 1

    # row loop: n-2 iterations
    lea    -2(%r13), %rsi

.Lrow:
    # number of interior columns
    lea    -2(%r13), %rdi

    # split into 4-wide vector groups + scalar tail
    mov    %rdi, %rdx
    shr    $2, %rdx              # rdx = (n-2) / 4
    and    $3, %rdi              # rdi = (n-2) % 4

    # column byte offset starts at 8 (column 1)
    mov    $8, %rax

    # ---- AVX2 vector loop (4 doubles per iteration) ----
.Lvec:
    vmovupd  (%r10,%rax), %ymm0       # centre
    vmovupd  (%r9,%rax),  %ymm1       # up
    vmovupd  (%r11,%rax), %ymm2       # down
    vmovupd  -8(%r10,%rax), %ymm3     # left
    vmovupd  8(%r10,%rax),  %ymm4     # right

    vaddpd   %ymm1, %ymm0, %ymm0
    vaddpd   %ymm2, %ymm0, %ymm0
    vaddpd   %ymm3, %ymm0, %ymm0
    vaddpd   %ymm4, %ymm0, %ymm0
    vmulpd   %ymm15, %ymm0, %ymm0
    vmovupd  %ymm0, (%rcx,%rax)

    add    $32, %rax
    dec    %rdx
    jnz    .Lvec

    # ---- scalar tail ----
.Ltail:
    vmovsd   (%r10,%rax), %xmm0
    vaddsd   (%r9,%rax),  %xmm0, %xmm0
    vaddsd   (%r11,%rax), %xmm0, %xmm0
    vaddsd   -8(%r10,%rax), %xmm0, %xmm0
    vaddsd   8(%r10,%rax),  %xmm0, %xmm0
    vmulsd   %xmm15, %xmm0, %xmm0
    vmovsd   %xmm0, (%rcx,%rax)

    add    $8, %rax
    dec    %rdi
    jnz    .Ltail

    # advance row pointers
    add    %rbx, %r9
    add    %rbx, %r10
    add    %rbx, %r11
    add    %rbx, %rcx

    dec    %rsi
    jnz    .Lrow

    # swap source and destination for next pass
    xchg   %r14, %r15

    dec    %r12
    jnz    .Louter

    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    ret

    .size jacobi2d, .-jacobi2d

    .section .note.GNU-stack,"",@progbits
