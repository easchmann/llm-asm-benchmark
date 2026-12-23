.text
.globl trmm
.type trmm,@function

# void trmm(long m, long n, double alpha, const double *A, double *B)
# rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B

trmm:
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # broadcast alpha into ymm1 and keep xmm0 for scalar tail
    vbroadcastsd %xmm0, %ymm1

    # m in rdi, n in rsi, A in rdx, B in rcx
    movq    %rdi, %r8          # r8 = m
    leaq    (,%r8,8), %r9      # r9 = m*8 = A row stride in bytes
    leaq    (,%rsi,8), %r10    # r10 = n*8 = B row stride in bytes

    xorq    %r11, %r11         # r11 = i, outer loop index

.Louter:
    cmpq    %rdi, %r11
    jge     .Ldoneregs

    movq    %r11, %r12         # r12 = k, starts at i+1
    incq    %r12

.Linner:
    cmpq    %rdi, %r12
    jge     .LscaleRow

    # A[k,i] : address = A + k*(m*8) + i*8
    movq    %r12, %r13
    imulq   %r9, %r13          # r13 = k * m*8
    addq    %rdx, %r13         # r13 = row k of A
    leaq    (%r13,%r11,8), %r13 # address of A[k,i]
    vmovsd  (%r13), %xmm2       # xmm2 = A[k,i]

    # compute B row k pointer: Bk = rcx + k*r10
    movq    %r12, %r14
    imulq   %r10, %r14
    addq    %rcx, %r14          # r14 = Bk

    # broadcast A[k,i] into ymm3
    vbroadcastsd %xmm2, %ymm3

    # recompute Bi pointer
    movq    %r11, %rax
    imulq   %r10, %rax
    addq    %rcx, %rax          # rax = Bi

    xorq    %r15, %r15          # column index j = 0
.Lcolloop:
    movq    %rsi, %rbx
    subq    %r15, %rbx
    cmpq    $4, %rbx
    jl      .Lcoltail

    vmovupd (%rax,%r15,8), %ymm4      # B[i, j..j+3]
    vmovupd (%r14,%r15,8), %ymm5      # B[k, j..j+3]
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r15,8)
    addq    $4, %r15
    jmp     .Lcolloop

.Lcoltail:
    cmpq    %rsi, %r15
    jge     .Lcoldone
    vmovsd  (%rax,%r15,8), %xmm4
    vmovsd  (%r14,%r15,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%r15,8)
    incq    %r15
    jmp     .Lcoltail

.Lcoldone:
    incq    %r12
    jmp     .Linner

.LscaleRow:
    # multiply B[i,:] by alpha
    movq    %r11, %rax
    imulq   %r10, %rax
    addq    %rcx, %rax

    xorq    %r15, %r15
.Lscaleloop:
    movq    %rsi, %rbx
    subq    %r15, %rbx
    cmpq    $4, %rbx
    jl      .Lscaletail

    vmovupd (%rax,%r15,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4
    vmovupd %ymm4, (%rax,%r15,8)
    addq    $4, %r15
    jmp     .Lscaleloop

.Lscaletail:
    cmpq    %rsi, %r15
    jge     .Lscaledone
    vmovsd  (%rax,%r15,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax,%r15,8)
    incq    %r15
    jmp     .Lscaletail

.Lscaledone:
    incq    %r11
    jmp     .Louter

.Ldoneregs:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Ldone:
    ret

.size trmm, .-trmm
