# jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each step does two sweeps: A -> B, then B -> A.
# The sum is evaluated in the same order as the reference:
#   ((((c + left) + right) + below) + above) * 0.2
# No FMA is used, so results match the scalar reference bit for bit.

        .text
        .p2align 4

# One Jacobi sweep reading from \src and writing the interior of \dst.
# Uses: r9 = row stride in bytes, r14 = n-1, ymm15 = broadcast 0.2
# Clobbers: rax, rbx, r8, r10, r11, r12, r13, ymm0
.macro SWEEP src, dst
        mov     \src, %r10
        add     %r9, %r10               # r10 = &src[1][0]
        mov     \dst, %r11
        add     %r9, %r11               # r11 = &dst[1][0]
        mov     $1, %r8                 # i = 1
.Lrow\@:
        lea     (%r10,%r9), %r12        # row i+1
        mov     %r10, %r13
        sub     %r9, %r13               # row i-1
        mov     $1, %rax                # j = 1
.Lvec\@:
        lea     4(%rax), %rbx
        cmp     %r14, %rbx              # need j+4 <= n-1
        ja      .Lsc\@
        vmovupd (%r10,%rax,8), %ymm0
        vaddpd  -8(%r10,%rax,8), %ymm0, %ymm0
        vaddpd  8(%r10,%rax,8), %ymm0, %ymm0
        vaddpd  (%r12,%rax,8), %ymm0, %ymm0
        vaddpd  (%r13,%rax,8), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r11,%rax,8)
        mov     %rbx, %rax
        jmp     .Lvec\@
.Lsc\@:
        cmp     %r14, %rax              # j < n-1
        jae     .Lrowend\@
        vmovsd  (%r10,%rax,8), %xmm0
        vaddsd  -8(%r10,%rax,8), %xmm0, %xmm0
        vaddsd  8(%r10,%rax,8), %xmm0, %xmm0
        vaddsd  (%r12,%rax,8), %xmm0, %xmm0
        vaddsd  (%r13,%rax,8), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rax,8)
        inc     %rax
        jmp     .Lsc\@
.Lrowend\@:
        add     %r9, %r10
        add     %r9, %r11
        inc     %r8
        cmp     %r14, %r8               # i < n-1
        jb      .Lrow\@
.endm

        .globl  jacobi2d
        .type   jacobi2d, @function
jacobi2d:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        vbroadcastsd .LC0(%rip), %ymm15 # 0.2 in every lane
        lea     (,%rsi,8), %r9          # row stride in bytes
        lea     -1(%rsi), %r14          # n-1

.Ltstep:
        SWEEP   %rdx, %rcx              # B <- f(A)
        SWEEP   %rcx, %rdx              # A <- f(B)
        dec     %rdi
        jnz     .Ltstep

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .p2align 3
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
