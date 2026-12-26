    .text
    .globl lu
    .type lu, @function
# long lu(long n, double *A, long *ipiv)
# rdi = n, rsi = A, rdx = ipiv
lu:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    0(,%rdi,8), %r9          # row stride in bytes
    xorl    %eax, %eax               # info = 0
    xorl    %r8d, %r8d               # k = 0
    vpcmpeqd %xmm7, %xmm7, %xmm7
    vpsrlq  $1, %xmm7, %xmm7         # abs mask 0x7FFF...F

.Lk_loop:
    cmpq    %rdi, %r8
    jge     .Ldone

    movq    %r8, %r10
    imulq   %r9, %r10
    leaq    (%rsi,%r10), %r14        # r14 = &A[k][0]
    leaq    (%r14,%r8,8), %r10       # r10 = &A[k][k]

    # ---- pivot search ----
    vmovsd  (%r10), %xmm0
    vandpd  %xmm7, %xmm0, %xmm0      # max = |A[k][k]|
    movq    %r8, %r11                # p = k
    leaq    1(%r8), %rcx             # i = k+1
    leaq    (%r10,%r9), %r12         # &A[i][k]
.Lpiv_loop:
    cmpq    %rdi, %rcx
    jge     .Lpiv_done
    vmovsd  (%r12), %xmm1
    vandpd  %xmm7, %xmm1, %xmm1
    vucomisd %xmm0, %xmm1            # compare |A[i][k]| with max
    jbe     .Lpiv_next               # not greater (or unordered)
    vmovapd %xmm1, %xmm0
    movq    %rcx, %r11
.Lpiv_next:
    incq    %rcx
    addq    %r9, %r12
    jmp     .Lpiv_loop
.Lpiv_done:
    movq    %r11, (%rdx,%r8,8)       # ipiv[k] = p

    movq    %r11, %r13
    imulq   %r9, %r13
    addq    %rsi, %r13               # r13 = &A[p][0]
    vmovsd  (%r13,%r8,8), %xmm1      # A[p][k]
    vxorpd  %xmm2, %xmm2, %xmm2
    vucomisd %xmm2, %xmm1
    jp      .Lnonzero
    je      .Lzero

.Lnonzero:
    cmpq    %r8, %r11
    je      .Lnoswap
    xorl    %ecx, %ecx
.Lswap_loop:
    cmpq    %rdi, %rcx
    jge     .Lnoswap
    vmovsd  (%r14,%rcx,8), %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vmovsd  %xmm2, (%r14,%rcx,8)
    vmovsd  %xmm1, (%r13,%rcx,8)
    incq    %rcx
    jmp     .Lswap_loop
.Lnoswap:
    vmovsd  (%r10), %xmm2            # pivot A[k][k]
    leaq    1(%r8), %rcx
    leaq    (%r10,%r9), %r12
.Ldiv_loop:
    cmpq    %rdi, %rcx
    jge     .Lupdate
    vmovsd  (%r12), %xmm1
    vdivsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12)
    addq    %r9, %r12
    incq    %rcx
    jmp     .Ldiv_loop

.Lzero:
    testq   %rax, %rax
    jnz     .Lupdate
    leaq    1(%r8), %rax

    # ---- trailing submatrix update ----
.Lupdate:
    movq    %rdi, %r15
    subq    %r8, %r15
    decq    %r15                     # m = n-k-1
    jle     .Lk_next
    movq    %r15, %r14
    andq    $-4, %r14                # vector count
    leaq    8(%r10), %rbx            # &A[k][k+1]
    leaq    (%r10,%r9), %r12         # &A[i][k], i = k+1
    movq    %r15, %rcx               # row counter
.Li_loop:
    vbroadcastsd (%r12), %ymm1       # a = A[i][k]
    leaq    8(%r12), %r13            # &A[i][k+1]
    xorl    %r11d, %r11d
.Lv_loop:
    cmpq    %r14, %r11
    jge     .Ls_loop
    vmovupd (%rbx,%r11,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd (%r13,%r11,8), %ymm3
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%r11,8)
    addq    $4, %r11
    jmp     .Lv_loop
.Ls_loop:
    cmpq    %r15, %r11
    jge     .Lrow_done
    vmovsd  (%rbx,%r11,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r13,%r11,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%r11,8)
    incq    %r11
    jmp     .Ls_loop
.Lrow_done:
    addq    %r9, %r12
    decq    %rcx
    jnz     .Li_loop

.Lk_next:
    incq    %r8
    jmp     .Lk_loop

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
