        .section .rodata
        .align 8
.Labsmask:
        .quad 0x7fffffffffffffff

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

        leaq    0(,%rdi,8), %r8         # row stride in bytes
        xorl    %r15d, %r15d            # info = 0
        xorl    %ebx, %ebx              # k = 0
        movq    %rsi, %r9               # r9 = &A[k][0]
        vmovsd  .Labsmask(%rip), %xmm7

.Lk_loop:
        cmpq    %rdi, %rbx
        jge     .Ldone

        # ---- pivot search in column k ----
        leaq    (%r9,%rbx,8), %r13      # &A[k][k]
        vmovsd  (%r13), %xmm0
        vandpd  %xmm7, %xmm0, %xmm0     # maxv = |A[k][k]|
        movq    %rbx, %r12              # p = k
        leaq    1(%rbx), %r11           # i = k+1
.Ls_loop:
        cmpq    %rdi, %r11
        jge     .Ls_done
        addq    %r8, %r13
        vmovsd  (%r13), %xmm1
        vandpd  %xmm7, %xmm1, %xmm1
        vucomisd %xmm0, %xmm1           # compare v with maxv
        jbe     .Ls_next                # not strictly greater (or NaN)
        vmovapd %xmm1, %xmm0
        movq    %r11, %r12
.Ls_next:
        incq    %r11
        jmp     .Ls_loop
.Ls_done:
        movq    %r12, (%rdx,%rbx,8)     # ipiv[k] = p

        vxorpd  %xmm1, %xmm1, %xmm1
        vucomisd %xmm1, %xmm0
        jp      .Lnonzero
        jne     .Lnonzero
        # zero pivot
        testq   %r15, %r15
        jnz     .Lnext_k
        leaq    1(%rbx), %r15
        jmp     .Lnext_k

.Lnonzero:
        cmpq    %rbx, %r12
        je      .Lnoswap
        # ---- swap full rows k and p ----
        movq    %r12, %r14
        imulq   %r8, %r14
        addq    %rsi, %r14              # &A[p][0]
        movq    %r9, %r13               # &A[k][0]
        movq    %rdi, %rcx
.Lsw4:
        cmpq    $4, %rcx
        jb      .Lsw1
        vmovupd (%r13), %ymm1
        vmovupd (%r14), %ymm2
        vmovupd %ymm2, (%r13)
        vmovupd %ymm1, (%r14)
        addq    $32, %r13
        addq    $32, %r14
        subq    $4, %rcx
        jmp     .Lsw4
.Lsw1:
        testq   %rcx, %rcx
        jz      .Lnoswap
        vmovsd  (%r13), %xmm1
        vmovsd  (%r14), %xmm2
        vmovsd  %xmm2, (%r13)
        vmovsd  %xmm1, (%r14)
        addq    $8, %r13
        addq    $8, %r14
        decq    %rcx
        jmp     .Lsw1

.Lnoswap:
        vmovsd  (%r9,%rbx,8), %xmm0     # pivot
        movq    %rdi, %rax
        subq    %rbx, %rax
        decq    %rax                    # m = n-k-1 trailing columns
        leaq    1(%rbx), %r11           # i = k+1
        leaq    (%r9,%r8), %r13         # &A[i][0]
.Li_loop:
        cmpq    %rdi, %r11
        jge     .Lnext_k
        vmovsd  (%r13,%rbx,8), %xmm1
        vdivsd  %xmm0, %xmm1, %xmm1     # l = A[i][k] / pivot
        vmovsd  %xmm1, (%r13,%rbx,8)
        vbroadcastsd %xmm1, %ymm2
        leaq    8(%r13,%rbx,8), %r14    # &A[i][k+1]
        leaq    8(%r9,%rbx,8), %r10     # &A[k][k+1]
        movq    %rax, %rcx
.Lj4:
        cmpq    $4, %rcx
        jb      .Lj1
        vmovupd (%r10), %ymm3
        vmulpd  %ymm2, %ymm3, %ymm3
        vmovupd (%r14), %ymm4
        vsubpd  %ymm3, %ymm4, %ymm4
        vmovupd %ymm4, (%r14)
        addq    $32, %r10
        addq    $32, %r14
        subq    $4, %rcx
        jmp     .Lj4
.Lj1:
        testq   %rcx, %rcx
        jz      .Lj_done
        vmovsd  (%r10), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  (%r14), %xmm4
        vsubsd  %xmm3, %xmm4, %xmm4
        vmovsd  %xmm4, (%r14)
        addq    $8, %r10
        addq    $8, %r14
        decq    %rcx
        jmp     .Lj1
.Lj_done:
        addq    %r8, %r13
        incq    %r11
        jmp     .Li_loop

.Lnext_k:
        incq    %rbx
        addq    %r8, %r9
        jmp     .Lk_loop

.Ldone:
        movq    %r15, %rax
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret
        .size lu, .-lu
        .section .note.GNU-stack,"",@progbits
