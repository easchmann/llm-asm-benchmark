.globl trmm
.text
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
    testq   %rdi, %rdi
    jle     .Ldone
    testq   %rsi, %rsi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    movq    %rdi, %r8          # m
    movq    %rsi, %r9          # n
    movq    %rdx, %r10         # A
    movq    %rcx, %r11         # B

    movq    %rsp, %rbp         # saved rsp for cleanup

    movq    %r8, %r12
    shlq    $3, %r12           # A row stride (bytes) = m*8

    movq    %r9, %r13
    shlq    $3, %r13           # B row stride (bytes) = n*8

    # allocate temp buffer for one row (n doubles), 32-byte aligned
    movq    %r9, %rax
    shlq    $3, %rax
    addq    $32, %rax
    subq    %rax, %rsp
    andq    $-32, %rsp
    movq    %rsp, %r14         # r14 = temp buffer base

    xorq    %rbx, %rbx         # i = 0

.Lrow_loop:
    cmpq    %r8, %rbx
    jge     .Lrow_done

    # &B[i,0]
    movq    %rbx, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    movq    %rax, %r15

    # copy B[i,:] into temp buffer (k == i term, coefficient 1)
    xorq    %rcx, %rcx
.Lcopy_loop:
    movq    %r9, %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .Lcopy_scalar
    vmovupd (%r15, %rcx, 8), %ymm1
    vmovupd %ymm1, (%r14, %rcx, 8)
    addq    $4, %rcx
    jmp     .Lcopy_loop
.Lcopy_scalar:
    cmpq    %r9, %rcx
    jge     .Lcopy_done
    movsd   (%r15, %rcx, 8), %xmm1
    movsd   %xmm1, (%r14, %rcx, 8)
    incq    %rcx
    jmp     .Lcopy_scalar
.Lcopy_done:

    # accumulate sum_{k=i+1}^{m-1} A[k,i] * B[k,:]
    leaq    1(%rbx), %rsi       # k = i + 1
.Lk_loop:
    cmpq    %r8, %rsi
    jge     .Lk_done

    # &A[k,i]
    movq    %rsi, %rax
    imulq   %r12, %rax
    addq    %r10, %rax
    leaq    (%rax, %rbx, 8), %rax
    movsd   (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # &B[k,0]
    movq    %rsi, %rax
    imulq   %r13, %rax
    addq    %r11, %rax
    movq    %rax, %rdi

    xorq    %rax, %rax
.Lacc_loop:
    movq    %r9, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .Lacc_scalar
    vmovupd (%rdi, %rax, 8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r14, %rax, 8), %ymm3, %ymm3
    vmovupd %ymm3, (%r14, %rax, 8)
    addq    $4, %rax
    jmp     .Lacc_loop
.Lacc_scalar:
    cmpq    %r9, %rax
    jge     .Lacc_done
    movsd   (%rdi, %rax, 8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r14, %rax, 8), %xmm3
    movsd   %xmm3, (%r14, %rax, 8)
    incq    %rax
    jmp     .Lacc_scalar
.Lacc_done:

    incq    %rsi
    jmp     .Lk_loop
.Lk_done:

    # multiply temp buffer by alpha, store into B[i,:]
    vbroadcastsd %xmm0, %ymm4
    xorq    %rax, %rax
.Lstore_loop:
    movq    %r9, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .Lstore_scalar
    vmovupd (%r14, %rax, 8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r15, %rax, 8)
    addq    $4, %rax
    jmp     .Lstore_loop
.Lstore_scalar:
    cmpq    %r9, %rax
    jge     .Lstore_done
    movsd   (%r14, %rax, 8), %xmm5
    mulsd   %xmm0, %xmm5
    movsd   %xmm5, (%r15, %rax, 8)
    incq    %rax
    jmp     .Lstore_scalar
.Lstore_done:

    incq    %rbx
    jmp     .Lrow_loop

.Lrow_done:
    movq    %rbp, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
.Ldone:
    ret
