.text
.globl trmm
.type trmm, @function

trmm:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11

    # System V AMD64: rdi=m, rsi=n, xmm0=alpha, rdx=A, rcx=B
    movq  %rdi, %r12         # m
    movq  %rsi, %r13         # n
    movsd %xmm0, %xmm1       # alpha (scalar)
    movq  %rdx, %r14         # A base
    movq  %rcx, %r15         # B base

    vbroadcastsd %xmm0, %ymm2   # ymm2 = [alpha, alpha, alpha, alpha]

    # Byte strides
    movq  %r12, %r10
    shlq  $3, %r10             # r10 = m*8 (A row stride)
    movq  %r13, %r11
    shlq  $3, %r11             # r11 = n*8 (B row stride)

    xorq  %rax, %rax           # i = 0
.Lrow:
    cmpq  %r12, %rax
    jge   .Ldone

    # rbx = &B[i][0]
    movq  %rax, %r9
    imulq %r11, %r9
    leaq  (%r15, %r9), %rbx

    xorq  %rcx, %rcx           # j = 0
.Lcol:
    cmpq  %r13, %rcx
    jge   .Lnext_row

    # Vector path if >= 4 columns remain
    movq  %r13, %r9
    subq  %rcx, %r9
    cmpq  $4, %r9
    jl    .Lscalar

    # acc = alpha * B[i][rcx..rcx+3]
    vmulpd (%rbx, %rcx, 8), %ymm2, %ymm0

    # rdx = &A[i+1][i]
    leaq  1(%rax), %r9
    imulq %r12, %r9
    addq  %rax, %r9
    shlq  $3, %r9
    leaq  (%r14, %r9), %rdx

    # r8 = &B[i+1][rcx]
    leaq  1(%rax), %r9
    imulq %r13, %r9
    addq  %rcx, %r9
    shlq  $3, %r9
    leaq  (%r15, %r9), %r8

    leaq  1(%rax), %r9         # k = i+1
.Lkv:
    cmpq  %r12, %r9
    jge   .Lkv_done

    # acc += (A[k][i]*alpha) * B[k][rcx..rcx+3]
    movsd (%rdx), %xmm3
    mulsd %xmm1, %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmulpd (%r8), %ymm3, %ymm3
    vaddpd %ymm3, %ymm0, %ymm0

    addq  %r10, %rdx
    addq  %r11, %r8
    incq  %r9
    jmp   .Lkv

.Lkv_done:
    vmovupd %ymm0, (%rbx, %rcx, 8)
    addq  $4, %rcx
    jmp   .Lcol

    # Scalar path: 1-3 remaining columns
.Lscalar:
    movsd (%rbx, %rcx, 8), %xmm0

    leaq  1(%rax), %r9
    imulq %r12, %r9
    addq  %rax, %r9
    shlq  $3, %r9
    leaq  (%r14, %r9), %rdx

    leaq  1(%rax), %r9
    imulq %r13, %r9
    addq  %rcx, %r9
    shlq  $3, %r9
    leaq  (%r15, %r9), %r8

    leaq  1(%rax), %r9
.Lks:
    cmpq  %r12, %r9
    jge   .Lks_done

    movsd (%rdx), %xmm3
    mulsd (%r8), %xmm3
    addsd %xmm3, %xmm0

    addq  %r10, %rdx
    addq  %r11, %r8
    incq  %r9
    jmp   .Lks

.Lks_done:
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rbx, %rcx, 8)

    incq  %rcx
    jmp   .Lcol

.Lnext_row:
    incq  %rax
    jmp   .Lrow

.Ldone:
    vzeroupper
    popq  %r11
    popq  %r10
    popq  %r9
    popq  %r8
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret

.size trmm, .-trmm
