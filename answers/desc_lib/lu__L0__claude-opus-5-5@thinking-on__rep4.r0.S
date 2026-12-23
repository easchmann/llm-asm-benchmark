# long lu(long n, double *A, long *ipiv)
# In-place LU factorization with partial pivoting (row-major A).
# System V AMD64: rdi = n, rsi = A, rdx = ipiv. The result goes in rax.
# The update step uses a separate multiply and subtract, not FMA,
# so the rounding matches the C code exactly.

        .section .rodata
        .align 16
.LABS:
        .quad 0x7fffffffffffffff, 0x7fffffffffffffff

        .text
        .globl lu
        .type lu, @function
lu:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        xorl    %eax, %eax              # info = 0
        leaq    (,%rdi,8), %r9          # r9 = row stride in bytes
        xorl    %r8d, %r8d              # k = 0
        movq    %rsi, %r10              # r10 = &A[k*n]

.Lk:
        cmpq    %rdi, %r8
        jge     .Ldone

        # ---- pivot search ----
        movq    %r8, %rcx               # p = k
        vmovsd  (%r10,%r8,8), %xmm1
        vandpd  .LABS(%rip), %xmm1, %xmm1   # best = |A[k,k]|
        leaq    1(%r8), %r11            # i = k+1
        leaq    (%r10,%r9), %rbx        # &A[i*n]
.Lpiv:
        cmpq    %rdi, %r11
        jge     .Lpivdone
        vmovsd  (%rbx,%r8,8), %xmm0
        vandpd  .LABS(%rip), %xmm0, %xmm0
        vucomisd %xmm1, %xmm0           # |A[i,k]| > best ?
        jbe     .Lpivnext               # not above, or unordered
        movq    %r11, %rcx
        vmovapd %xmm0, %xmm1
.Lpivnext:
        incq    %r11
        addq    %r9, %rbx
        jmp     .Lpiv
.Lpivdone:
        movq    %rcx, (%rdx,%r8,8)      # ipiv[k] = p
        movq    %rcx, %r12
        imulq   %r9, %r12
        addq    %rsi, %r12              # r12 = &A[p*n]
        vmovsd  (%r12,%r8,8), %xmm0
        vxorpd  %xmm2, %xmm2, %xmm2
        vucomisd %xmm2, %xmm0
        jp      .Lnz                    # NaN is != 0
        jne     .Lnz
        # pivot is zero
        testq   %rax, %rax
        jnz     .Lupd
        leaq    1(%r8), %rax            # info = k+1
        jmp     .Lupd

.Lnz:
        cmpq    %r8, %rcx
        je      .Ldiv
        # ---- swap rows k and p ----
        xorl    %r11d, %r11d
        movq    %rdi, %r13
        andq    $-4, %r13
.Lsw4:
        cmpq    %r13, %r11
        jge     .Lsw1
        vmovupd (%r10,%r11,8), %ymm0
        vmovupd (%r12,%r11,8), %ymm1
        vmovupd %ymm1, (%r10,%r11,8)
        vmovupd %ymm0, (%r12,%r11,8)
        addq    $4, %r11
        jmp     .Lsw4
.Lsw1:
        cmpq    %rdi, %r11
        jge     .Ldiv
        vmovsd  (%r10,%r11,8), %xmm0
        vmovsd  (%r12,%r11,8), %xmm1
        vmovsd  %xmm1, (%r10,%r11,8)
        vmovsd  %xmm0, (%r12,%r11,8)
        incq    %r11
        jmp     .Lsw1

        # ---- scale column below the pivot ----
.Ldiv:
        vmovsd  (%r10,%r8,8), %xmm1     # pivot A[k,k]
        leaq    1(%r8), %r11
        leaq    (%r10,%r9), %rbx
.Ldivl:
        cmpq    %rdi, %r11
        jge     .Lupd
        vmovsd  (%rbx,%r8,8), %xmm0
        vdivsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbx,%r8,8)
        incq    %r11
        addq    %r9, %rbx
        jmp     .Ldivl

        # ---- trailing submatrix update ----
.Lupd:
        leaq    1(%r8), %r11            # i = k+1
        leaq    (%r10,%r9), %rbx        # &A[i*n]
        movq    %rdi, %r13
        subq    %r8, %r13
        decq    %r13                    # m = n-k-1
        movq    %r13, %r14
        andq    $-4, %r14               # m rounded down to a multiple of 4
        leaq    8(%r10,%r8,8), %r15     # &A[k, k+1]
.Lui:
        cmpq    %rdi, %r11
        jge     .Lknext
        vbroadcastsd (%rbx,%r8,8), %ymm2    # A[i,k]
        leaq    8(%rbx,%r8,8), %r12     # &A[i, k+1]
        xorl    %ecx, %ecx
.Luj4:
        cmpq    %r14, %rcx
        jge     .Luj1
        vmovupd (%r15,%rcx,8), %ymm0
        vmulpd  %ymm2, %ymm0, %ymm0
        vmovupd (%r12,%rcx,8), %ymm1
        vsubpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%r12,%rcx,8)
        addq    $4, %rcx
        jmp     .Luj4
.Luj1:
        cmpq    %r13, %rcx
        jge     .Luinext
        vmovsd  (%r15,%rcx,8), %xmm0
        vmulsd  %xmm2, %xmm0, %xmm0
        vmovsd  (%r12,%rcx,8), %xmm1
        vsubsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12,%rcx,8)
        incq    %rcx
        jmp     .Luj1
.Luinext:
        incq    %r11
        addq    %r9, %rbx
        jmp     .Lui

.Lknext:
        incq    %r8
        addq    %r9, %r10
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
