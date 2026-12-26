    .text
    .globl lu
    .type lu, @function
# long lu(long n /*rdi*/, double *A /*rsi*/, long *ipiv /*rdx*/)
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    xorl    %eax, %eax              # info = 0
    movq    %rdi, %rbx
    shlq    $3, %rbx                # rbx = row stride in bytes
    xorl    %r8d, %r8d              # k = 0
    movq    %rsi, %r9               # r9 = &A[k*n]

    vpcmpeqd %xmm7, %xmm7, %xmm7
    vpsrlq  $1, %xmm7, %xmm7        # abs mask 0x7fff...

.Lk:
    cmpq    %rdi, %r8
    jge     .Ldone

    # ---- pivot search ----
    leaq    (%r9,%r8,8), %r12       # r12 = &A[k,k]
    vmovsd  (%r12), %xmm0
    vandpd  %xmm7, %xmm0, %xmm2     # best = |A[k,k]|
    movq    %r8, %r10               # p = k
    leaq    1(%r8), %r11            # i = k+1
    movq    %r12, %r13
    addq    %rbx, %r13              # &A[i,k]
.Lps:
    cmpq    %rdi, %r11
    jge     .Lpsd
    vmovsd  (%r13), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0
    vucomisd %xmm2, %xmm0
    jbe     .Lpsn
    vmovapd %xmm0, %xmm2
    movq    %r11, %r10
.Lpsn:
    incq    %r11
    addq    %rbx, %r13
    jmp     .Lps
.Lpsd:
    movq    %r10, (%rdx,%r8,8)      # ipiv[k] = p
    movq    %r10, %r14
    imulq   %rbx, %r14
    addq    %rsi, %r14              # r14 = &A[p*n]
    vmovsd  (%r14,%r8,8), %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vucomisd %xmm1, %xmm0
    jp      .Lnz
    jne     .Lnz
    # pivot == 0
    testq   %rax, %rax
    jnz     .Lupd
    leaq    1(%r8), %rax
    jmp     .Lupd

.Lnz:
    cmpq    %r8, %r10
    je      .Ldiv
    # ---- swap rows k and p ----
    xorl    %ecx, %ecx
    movq    %rdi, %r15
    andq    $-4, %r15
.Lsw4:
    cmpq    %r15, %rcx
    jge     .Lsw1
    vmovupd (%r9,%rcx,8), %ymm0
    vmovupd (%r14,%rcx,8), %ymm1
    vmovupd %ymm1, (%r9,%rcx,8)
    vmovupd %ymm0, (%r14,%rcx,8)
    addq    $4, %rcx
    jmp     .Lsw4
.Lsw1:
    cmpq    %rdi, %rcx
    jge     .Ldiv
    vmovsd  (%r9,%rcx,8), %xmm0
    vmovsd  (%r14,%rcx,8), %xmm1
    vmovsd  %xmm1, (%r9,%rcx,8)
    vmovsd  %xmm0, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Lsw1

.Ldiv:
    vmovsd  (%r12), %xmm1           # pivot A[k,k]
    leaq    1(%r8), %r11
    movq    %r12, %r13
    addq    %rbx, %r13
.Ldl:
    cmpq    %rdi, %r11
    jge     .Lupd
    vmovsd  (%r13), %xmm0
    vdivsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13)
    incq    %r11
    addq    %rbx, %r13
    jmp     .Ldl

    # ---- trailing update ----
.Lupd:
    leaq    1(%r8), %r11            # i = k+1
    movq    %r9, %r13
    addq    %rbx, %r13              # r13 = &A[i*n]
    leaq    1(%r8), %r15            # j start
    movq    %rdi, %r10
    subq    $3, %r10                # vector loop bound: j < n-3
.Lui:
    cmpq    %rdi, %r11
    jge     .Lnextk
    vbroadcastsd (%r13,%r8,8), %ymm1
    movq    %r15, %rcx
.Luj4:
    cmpq    %r10, %rcx
    jge     .Luj1
    vmulpd  (%r9,%rcx,8), %ymm1, %ymm0
    vmovupd (%r13,%rcx,8), %ymm2
    vsubpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%rcx,8)
    addq    $4, %rcx
    jmp     .Luj4
.Luj1:
    cmpq    %rdi, %rcx
    jge     .Luin
    vmulsd  (%r9,%rcx,8), %xmm1, %xmm0
    vmovsd  (%r13,%rcx,8), %xmm2
    vsubsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Luj1
.Luin:
    incq    %r11
    addq    %rbx, %r13
    jmp     .Lui

.Lnextk:
    incq    %r8
    addq    %rbx, %r9
    jmp     .Lk

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size lu, .-lu
    .section .note.GNU-stack,"",@progbits
