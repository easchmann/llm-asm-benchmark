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

    # broadcast alpha into ymm1 and keep xmm0 for scalar tail
    vbroadcastsd %xmm0, %ymm1

    # m in rdi, n in rsi, A in rdx, B in rcx
    # row stride of A: rdi*8 (m columns)
    # row stride of B: rsi*8 (n columns)

    movq    %rdi, %r8          # r8 = m (row stride multiplier for A, in elements)
    leaq    (,%r8,8), %r9      # r9 = m*8 = A row stride in bytes
    leaq    (,%rsi,8), %r10    # r10 = n*8 = B row stride in bytes

    xorq    %r11, %r11         # r11 = i, outer loop index

.Louter:
    cmpq    %rdi, %r11
    jge     .Ldone

    # compute pointer to B row i: Bi = rcx + i*r10
    movq    %r11, %rax
    imulq   %r10, %rax
    addq    %rcx, %rax         # rax = Bi (pointer)

    # We'll accumulate result for row i into a temporary buffer using B itself:
    # Strategy: first scale B[i,:] in place is not safe since we need original
    # value during accumulation, but we accumulate additively, so start with
    # B[i,:] already present; we add scaled rows k>i on top, then multiply all by alpha at the end.
    # So: for k = i+1 .. m-1: B[i,:] += A[k,i] * B[k,:]
    # then B[i,:] *= alpha

    movq    %r11, %r12         # r12 = k, starts at i+1
    incq    %r12

.Linner:
    cmpq    %rdi, %r12
    jge     .LscaleRow

    # A[k,i] : address = A + k*(m*8) + i*8
    movq    %r12, %r13
    imulq   %r9, %r13          # r13 = k * m*8
    addq    %rdx, %r13         # r13 = row k of A
    movq    %r11, %r14
    leaq    (%r13,%r14,8), %r14 # address of A[k,i]  (r14 = row_k_ptr + i*8)
    vmovsd  (%r14), %xmm2       # xmm2 = A[k,i]

    # compute B row k pointer: Bk = rcx + k*r10
    movq    %r12, %r14
    imulq   %r10, %r14
    addq    %rcx, %r14          # r14 = Bk

    # broadcast A[k,i] into ymm3
    vbroadcastsd %xmm2, %ymm3

    movq    %rsi, %r15          # r15 = n, column counter
    xorq    %rax, %rax          # reuse rax? no, rax holds Bi pointer, need separate
    # Need Bi pointer preserved; recompute into a dedicated register
    jmp .Lcolloop_setup

.Lcolloop_setup:
    # recompute Bi pointer fresh (since rax was used for Bi originally but we need it stable)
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
    # multiply B[i,:] (at rax, recomputed) by alpha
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

.Ldone:
    ret

.size trmm, .-trmm
