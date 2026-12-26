    .text
    .globl gemm
    .type gemm, @function

gemm:
    pushq   %rbx
    movq    %rsi, %rbx
    andq    $-4, %rbx
    leaq    (%rsi, %rsi, 8), %r14      # r14 = 8 * nj
    vmovsd  %xmm1, %xmm3               # scalar beta
    vmovsd  %xmm0, %xmm2               # scalar alpha

    # broadcast beta to 4 doubles in ymm5
    vmovapd %xmm1, %xmm5
    vmovapd %xmm1, %ymm5
    vinsertf128 $1, %xmm5, %ymm5, %ymm5

.Lrow:
    testq   %rdi, %rdi
    je      .Ldone
    movq    %rcx, %r10
    movq    %rbx, %rax
.Lvscale:
    cmpq    %rbx, %rax
    jge     .Lsscale
    vmulpd  %ymm5, (%r10), %ymm1
    vmovupd %ymm1, (%r10)
    addq    $32, %r10
    addq    $4, %rax
    jmp     .Lvscale
.Lsscale:
    movq    %rsi, %rax
    subq    %rbx, %rax
    testq   %rax, %rax
    je      .Lsetup_k
.Lsscale_loop:
    mulsd   %xmm3, (%r10)
    addq    $8, %r10
    decq    %rax
    jne     .Lsscale_loop
.Lsetup_k:
    movq    %rdx, %r11
    movq    %r9, %r10
.Lkloop:
    testq   %r11, %r11
    je      .Lnext_row
    mulsd   %xmm2, (%r8)               # xmm0 = alpha * A[i][k]
    vmovapd %xmm0, %xmm0              # ensure xmm0 is the lower 128 bits
    vmovapd %xmm0, %ymm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0
    movq    %rbx, %rax
    movq    %rcx, %r12
    movq    %r10, %r13
.Lvec:
    cmpq    %rbx, %rax
    jge     .Lscal
    vmovupd (%r13), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  (%r12), %ymm1, %ymm1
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
    mulsd   %xmm0, (%r13)
    addsd   (%r13), (%r12)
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

    .size gemm, .-gemm
