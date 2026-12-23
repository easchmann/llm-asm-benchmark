    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    # rdi=tsteps, rsi=n, rdx=A, rcx=B
    test %rdi, %rdi
    jle  .Ldone
    cmp  $3, %rsi
    jl   .Ldone

    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r11                 # tsteps
    mov  %rsi, %r15                 # n
    mov  %rdx, %r12                 # A
    mov  %rcx, %r13                 # B

    # Row stride in bytes = n*8
    lea  (,%r15,8), %r14            # +stride
    neg  %r14
    mov  %r14, %rsi                 # -stride
    neg  %r14                       # +stride

    # 0.2 broadcast to all 4 YMM lanes (this was the bug!)
    movabs $0x3FC999999999999A, %rax
    movq %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15     # ymm15 = [0.2, 0.2, 0.2, 0.2]

.Ltsteps:
    mov  $2, %r10                   # 2 passes per time step

.Lpasses:
    lea  8(%r12,%r14), %rbx         # &Src[1][1]
    lea  8(%r13,%r14), %rcx         # &Dst[1][1]
    mov  $1, %rbp                   # row i = 1

.Lrows:
    mov  %r15, %rdi
    sub  $2, %rdi                   # cols = n-2
    mov  %rdi, %rax                 # remaining count

    # Try vectorized loop: 4 doubles per iteration
    cmp  $4, %rax
    jl   .Lscalar_check

.Lvec:
    vmovupd (%rbx), %ymm0           # center  [j, j+1, j+2, j+3]
    vmovupd -8(%rbx), %ymm1         # left    [j-1 .. j+2]
    vmovupd 8(%rbx), %ymm2          # right   [j+1 .. j+4]
    vmovupd (%rbx,%r14), %ymm3      # down row
    vmovupd (%rbx,%rsi), %ymm4      # up row

    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vaddpd %ymm3, %ymm0, %ymm0
    vaddpd %ymm4, %ymm0, %ymm0

    vmulpd %ymm15, %ymm0, %ymm0    # multiply by 0.2

    vmovupd %ymm0, (%rcx)

    add  $32, %rbx
    add  $32, %rcx
    sub  $4, %rax
    cmp  $4, %rax
    jge  .Lvec

.Lscalar_check:
    test %rax, %rax
    jle  .Lrows_next

.Lscalar:
    vmovsd (%rbx), %xmm0
    vaddsd -8(%rbx), %xmm0, %xmm0
    vaddsd 8(%rbx), %xmm0, %xmm0
    vaddsd (%rbx,%r14), %xmm0, %xmm0
    vaddsd (%rbx,%rsi), %xmm0, %xmm0

    vmulsd %xmm15, %xmm0, %xmm0

    vmovsd %xmm0, (%rcx)

    add  $8, %rbx
    add  $8, %rcx
    dec  %rax
    jnz  .Lscalar

.Lrows_next:
    # Advance to next row: &Src[i][n-1] + 16 = &Src[i+1][1]
    add  $16, %rbx
    add  $16, %rcx

    inc  %rbp
    mov  %r15, %r8
    dec  %r8                        # n-1
    cmp  %r8, %rbp
    jl   .Lrows

    xchg %r12, %r13                 # swap Src and Dst

    dec  %r10
    jnz  .Lpasses

    dec  %r11
    jnz  .Ltsteps

    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp

.Ldone:
    ret
