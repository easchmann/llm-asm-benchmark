# gesummv: y[i] = alpha * sum_j A[i][j]*x[j] + beta * sum_j B[i][j]*x[j]
# Uses tmp[i] = alpha * (A[i][:] . x) as the intermediate result.
# System V AMD64, GNU assembler, AT&T syntax. AVX (no AVX-512, no FMA needed).

    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    push %rbx
    push %r12

    # Argument setup
    mov  %rdi, %r12          # r12 = n
    mov  %rdi, %rbx          # rbx = row counter
    mov  %r9, %rsi           # rsi = x
    mov  24(%rsp), %r9       # r9  = y (stack arg; ret addr + 2 pushes)
    shl  $3, %rdi            # rdi = n*8 = row stride in bytes
    mov  %r12, %r10
    and  $-4, %r10           # r10 = vector length limit (n & ~3)

.Lrow:
    vxorpd %ymm4, %ymm4, %ymm4   # accA (4-lane vector accumulator)
    vxorpd %ymm5, %ymm5, %ymm5   # accB
    vxorpd %xmm2, %xmm2, %xmm2   # scalar accumulator A (for tail)
    vxorpd %xmm3, %xmm3, %xmm3   # scalar accumulator B (for tail)
    xor  %eax, %eax              # j = 0

.Lvec:
    cmp  %r10, %rax
    jae  .Lscalar
    vmovupd (%rsi,%rax,8), %ymm6     # x[j..j+3]
    vmovupd (%rdx,%rax,8), %ymm7     # A[i][j..j+3]
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm4, %ymm4
    vmovupd (%rcx,%rax,8), %ymm7     # B[i][j..j+3]
    vmulpd  %ymm6, %ymm7, %ymm7
    vaddpd  %ymm7, %ymm5, %ymm5
    add  $4, %rax
    jmp  .Lvec

.Lscalar:
    cmp  %r12, %rax
    jae  .Lreduce
    vmovsd (%rsi,%rax,8), %xmm6      # x[j]
    vmulsd (%rdx,%rax,8), %xmm6, %xmm6   # A[i][j] * x[j]
    vaddsd %xmm6, %xmm2, %xmm2
    vmovsd (%rcx,%rax,8), %xmm7      # B[i][j]
    vmulsd %xmm6, %xmm7, %xmm7       # B[i][j] * x[j]
    vaddsd %xmm7, %xmm3, %xmm3
    inc  %rax
    jmp  .Lscalar

.Lreduce:
    # Horizontal sum of accA into xmm2
    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm4, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm2, %xmm2
    # Horizontal sum of accB into xmm3
    vextractf128 $1, %ymm5, %xmm7
    vaddpd  %xmm5, %xmm7, %xmm7
    vhaddpd %xmm7, %xmm7, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    # tmp[i] = alpha * dotA ; y[i] = tmp[i] + beta * dotB
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8)
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%r8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r9)

    add  $8, %r8
    add  $8, %r9
    add  %rdi, %rdx                  # advance A row pointer
    add  %rdi, %rcx                  # advance B row pointer
    dec  %rbx
    jnz  .Lrow

    pop  %r12
    pop  %rbx
    ret
    .size gesummv, .-gesummv
