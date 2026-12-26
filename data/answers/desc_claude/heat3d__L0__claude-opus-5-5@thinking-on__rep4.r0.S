# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# The order of floating-point operations matches the C reference exactly,
# and no FMA is used:
#   t1 = ((xp - 2c) + xm) * 0.125
#   t2 = ((yp - 2c) + ym) * 0.125
#   t3 = ((zp - 2c) + zm) * 0.125
#   r  = ((t1 + t2) + t3) + c
# 2.0*c is computed as c + c, which gives the identical result.

        .section .rodata
        .align 8
.Lc0125:
        .double 0.125

        .text
        .globl  heat3d
        .type   heat3d, @function

# One sweep: reads src S, writes dst D.
# Registers on entry:
#   r8 = plane bytes, r9 = -plane, r10 = row bytes, r11 = -row, rsi = n-2
.macro SWEEP S, D
        mov     \S, %rbx
        add     %r8, %rbx
        add     %r10, %rbx
        add     $8, %rbx                # &S[1][1][1]
        mov     \D, %rbp
        add     %r8, %rbp
        add     %r10, %rbp
        add     $8, %rbp                # &D[1][1][1]
        mov     %rsi, %r12              # i count
.Li\@:
        mov     %rsi, %r13              # j count
.Lj\@:
        mov     %rbx, %r14
        mov     %rbp, %r15
        mov     %rsi, %rax              # k count
        cmp     $4, %rax
        jb      .Ltail\@
.Lvec\@:
        vmovupd (%r14), %ymm0
        vaddpd  %ymm0, %ymm0, %ymm1
        vmovupd (%r14,%r8), %ymm2
        vsubpd  %ymm1, %ymm2, %ymm2
        vaddpd  (%r14,%r9), %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2
        vmovupd (%r14,%r10), %ymm3
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%r14,%r11), %ymm3, %ymm3
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd 8(%r14), %ymm4
        vsubpd  %ymm1, %ymm4, %ymm4
        vaddpd  -8(%r14), %ymm4, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm4, %ymm2, %ymm2
        vaddpd  %ymm0, %ymm2, %ymm2
        vmovupd %ymm2, (%r15)
        add     $32, %r14
        add     $32, %r15
        sub     $4, %rax
        cmp     $4, %rax
        jae     .Lvec\@
.Ltail\@:
        test    %rax, %rax
        jz      .Lrowdone\@
.Lsc\@:
        vmovsd  (%r14), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1
        vmovsd  (%r14,%r8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%r14,%r9), %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  (%r14,%r10), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%r14,%r11), %xmm3, %xmm3
        vmulsd  %xmm15, %xmm3, %xmm3
        vmovsd  8(%r14), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vaddsd  -8(%r14), %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%r15)
        add     $8, %r14
        add     $8, %r15
        dec     %rax
        jnz     .Lsc\@
.Lrowdone\@:
        add     %r10, %rbx
        add     %r10, %rbp
        dec     %r13
        jnz     .Lj\@
        lea     (%rbx,%r10,2), %rbx     # skip j=n-1 and the next plane's j=0
        lea     (%rbp,%r10,2), %rbp
        dec     %r12
        jnz     .Li\@
.endm

heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        vbroadcastsd .Lc0125(%rip), %ymm15

        lea     0(,%rsi,8), %r10        # row stride bytes = n*8
        mov     %r10, %r11
        neg     %r11                    # -row
        mov     %r10, %r8
        imul    %rsi, %r8               # plane stride bytes = n*n*8
        mov     %r8, %r9
        neg     %r9                     # -plane
        sub     $2, %rsi                # m = n-2

.Lt:
        SWEEP   %rdx, %rcx              # B <- f(A)
        SWEEP   %rcx, %rdx              # A <- f(B)
        dec     %rdi
        jnz     .Lt

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d

        .section .note.GNU-stack,"",@progbits
