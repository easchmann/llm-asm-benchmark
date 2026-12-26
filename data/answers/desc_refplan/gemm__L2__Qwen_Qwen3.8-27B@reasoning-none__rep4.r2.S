    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx
    leaq    (%rsi, %rsi, 8), %r14
    leaq    (%r14, -8), %r14          # r14 = 8*nj
    vinsertf128 $1, %xmm1, %xmm1, %ymm5   # broadcast beta to ymm5
    movsd   %xmm1, %xmm3            # xmm3 = beta (scalar)
    movsd   %xmm0, %xmm2            # xmm2 = alpha (scalar)

.Lrow:
    testq   %rdi, %rdi
    je      .Ldone
    movq    %rcx, %r10
    movq    %rbx, %rax
.Lvscale:
    cmpq    %rbx, %rax
    jge     .Lsscale
    vmulpd  %ymm5, (%r10), %ymm1
    vmovapd %ymm1, (%r10)
    addq    $32, %r10
    addq    $4, %rax
    jmp     .Lvscale
.Lsscale:
    movq    %rsi, %rax
    subq    %rbx, %rax
    testq   %rax, %rax
    je      .Lsetup_k
.Lsscale_loop:
    movsd   (%r10), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   %xmm1, (%r10)
    addq    $8, %r10
    decq    %rax
    jne     .Lsscale_loop
.Lsetup_k:
    movq    %rdx, %r11
    movq    %r9, %r10
.Lkloop:
    testq   %r11, %r11
    je      .Lnext_row
    movsd   (%r8), %xmm1
    mulsd   %xmm2, %xmm1
    movsd   %xmm1, %xmm4
    vinsertf128 $1, %xmm1, %xmm1, %ymm0   # broadcast alpha*A[i][k] to ymm0
    movq    %rbx, %rax
    movq    %rcx, %r12
    movq    %r10, %r13
.Lvec:
    cmpq    %rbx, %rax
    jge     .Lscal
    vmovupd %ymm1, (%r13)
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm1, (%r12), %ymm1
    vmovupd %ymm1, (%r12)
    addq    $32, %r12
    addq    $32, %r13
    addq    $4, %rax
    jmp     .Lvec
.Lscal:
    movq    %rsi, %rax
    subq    %rbx, %rax
    testq   %rax, %rax
    je      .Ladv_k
.Lscal_loop:
    movsd   (%r13), %xmm1
    mulsd   %xmm4, %xmm1
    addsd   %xmm1, (%r12)
    addq    $8, %r12
    addq    $8, %r13
    decq    %rax
    jne     .Lscal_loop
.Ladv_k:
    addq    $8, %r8
    addq    %r14, %r10
    decq    %r11
    jmp     .Lkloop
.Lnext_row:
    addq    %r14, %rcx
    decq    %rdi
    jmp     .Lrow
.Ldone:
    popq    %rbx
    vzeroupper
    ret
