.text
.globl trmm
.type trmm,@function

trmm:
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    # broadcast alpha into ymm1 / xmm1
    vmovddup %xmm0, %xmm1          # xmm1 = [alpha, alpha]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = [alpha x4]

    movq    %rdi, %r8              # r8 = m
    movq    %rsi, %r9              # r9 = n
    movq    %rdx, %r10             # r10 = A
    movq    %rcx, %r11             # r11 = B

    xorq    %r12, %r12             # r12 = i, starting at 0

.Li_loop:
    cmpq    %r8, %r12
    jge     .Ldone

    # row pointer for B[i]: r13 = B + i*n*8
    movq    %r12, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r13    # r13 = &B[i*n]

    # k loop: k from i+1 to m-1
    leaq    1(%r12), %r14          # r14 = k = i+1

.Lk_loop:
    cmpq    %r8, %r14
    jge     .Lk_done

    # A[k*m + i] -> scalar
    movq    %r14, %rax
    imulq   %r8, %rax
    addq    %r12, %rax
    leaq    (%r10,%rax,8), %rax
    vmovsd  (%rax), %xmm2
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   # ymm2 = broadcast of A[k*m+i]

    # row pointer for B[k]: r15 = B + k*n*8
    movq    %r14, %rax
    imulq   %r9, %rax
    leaq    (%r11,%rax,8), %r15    # r15 = &B[k*n]

    # j loop, vectorized by 4 doubles
    xorq    %rbx, %rbx              # rbx = j = 0

.Lj_vec:
    movq    %r9, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .Lj_scalar_prep

    vmovupd (%r13,%rbx,8), %ymm3
    vmovupd (%r15,%rbx,8), %ymm4
    vfmadd231pd %ymm2, %ymm4, %ymm3     # ymm3 += ymm2 * ymm4
    vmovupd %ymm3, (%r13,%rbx,8)

    addq    $4, %rbx
    jmp     .Lj_vec

.Lj_scalar_prep:
    cmpq    %r9, %rbx
    jge     .Lk_next

.Lj_scalar:
    vmovsd  (%r13,%rbx,8), %xmm3
    vmovsd  (%r15,%rbx,8), %xmm4
    vfmadd231sd %xmm2, %xmm4, %xmm3
    vmovsd  %xmm3, (%r13,%rbx,8)
    incq    %rbx
    cmpq    %r9, %rbx
    jl      .Lj_scalar

.Lk_next:
    incq    %r14
    jmp     .Lk_loop

.Lk_done:
    # scale row i by alpha
    xorq    %rbx, %rbx

.Lscale_vec:
    movq    %r9, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      .Lscale_scalar_prep

    vmovupd (%r13,%rbx,8), %ymm3
    vmulpd  %ymm1, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rbx,8)

    addq    $4, %rbx
    jmp     .Lscale_vec

.Lscale_scalar_prep:
    cmpq    %r9, %rbx
    jge     .Li_next

.Lscale_scalar:
    vmovsd  (%r13,%rbx,8), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rbx,8)
    incq    %rbx
    cmpq    %r9, %rbx
    jl      .Lscale_scalar

.Li_next:
    incq    %r12
    jmp     .Li_loop

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
