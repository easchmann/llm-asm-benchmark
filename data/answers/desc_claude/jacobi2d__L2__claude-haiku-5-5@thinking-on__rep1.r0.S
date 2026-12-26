# jacobi2d: 5-point Jacobi stencil, two half-sweeps per time step.
# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# Arguments (System V): rdi = tsteps, rsi = n, rdx = A, rcx = B.
# Vectorized over j with AVX (4 doubles per ymm). Each lane performs the
# same additions in the same order as the scalar formula, so results are
# bit-identical to a straightforward scalar implementation.

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

# SWEEP src, dst
#   For i = 1..n-2, j = 1..n-2:
#     dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
#                        + src[i+1][j] + src[i-1][j])
#
# Register usage inside the macro:
#   r8  = pointer to src[i][j]      r9  = pointer to dst[i][j]
#   r10 = row stride in bytes       r14 = -row stride
#   r11 = rows remaining            r12 = src row base (row i)
#   r13 = dst row base (row i)      r15 = n-2 (columns per row)
#   rax = columns remaining
.macro SWEEP src, dst
        lea     (%\src,%r10,1), %r12        # src row 1
        lea     (%\dst,%r10,1), %r13        # dst row 1
        mov     %r15, %r11                  # n-2 rows

.Lrow\@:
        lea     8(%r12), %r8                # &src[i][1]
        lea     8(%r13), %r9                # &dst[i][1]
        mov     %r15, %rax                  # n-2 columns

.Lvec\@:
        cmp     $4, %rax
        jb      .Ltail\@
        vmovupd (%r8), %ymm0                # centre
        vmovupd -8(%r8), %ymm1              # left
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd 8(%r8), %ymm1               # right
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r8,%r10,1), %ymm1         # row i+1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd (%r8,%r14,1), %ymm1         # row i-1
        vaddpd  %ymm1, %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0        # * 0.2
        vmovupd %ymm0, (%r9)
        add     $32, %r8
        add     $32, %r9
        sub     $4, %rax
        jmp     .Lvec\@

.Ltail\@:
        test    %rax, %rax
        jz      .Lnext\@
        vmovsd  (%r8), %xmm0
        vaddsd  -8(%r8), %xmm0, %xmm0
        vaddsd  8(%r8), %xmm0, %xmm0
        vaddsd  (%r8,%r10,1), %xmm0, %xmm0
        vaddsd  (%r8,%r14,1), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r9)
        add     $8, %r8
        add     $8, %r9
        dec     %rax
        jmp     .Ltail\@

.Lnext\@:
        add     %r10, %r12
        add     %r10, %r13
        dec     %r11
        jnz     .Lrow\@
.endm

jacobi2d:
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rsi, %r10
        shl     $3, %r10                    # r10 = n * 8 (row stride)
        mov     %r10, %r14
        neg     %r14                        # r14 = -(row stride)
        lea     -2(%rsi), %r15              # r15 = n - 2

        vbroadcastsd .LC0(%rip), %ymm15     # 0.2 in all lanes

        test    %rdi, %rdi
        jle     .Ldone

.Ltime:
        SWEEP   rdx, rcx                    # B = stencil(A)
        SWEEP   rcx, rdx                    # A = stencil(B)
        dec     %rdi
        jnz     .Ltime

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        ret

        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
