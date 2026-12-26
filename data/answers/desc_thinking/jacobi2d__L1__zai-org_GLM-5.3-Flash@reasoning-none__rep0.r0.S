# ---------------------------------------------------------------------------
# jacobi2d.S -- 5-point 2D Jacobi stencil, double precision (AVX, x86-64 SysV)
#
# void jacobi2d(long tsteps, long n, double *A, double *B);
#
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# For tsteps time steps:
#   B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i+1][j]+A[i-1][j])
#   A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i+1][j]+B[i-1][j])
# for 1 <= i,j <= n-2 only (borders untouched).  Row-major, row stride n.
# ---------------------------------------------------------------------------

        .section .rodata
        .p2align 3
.Lc020: .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function
        .p2align 5
jacobi2d:
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        vbroadcastsd .Lc020(%rip), %ymm15    # all 4 lanes = 0.2

        mov     %rdi, %r12                   # tsteps
        mov     %rsi, %r15                   # n
        mov     %rsi, %rbx
        shl     $3, %rbx                     # row stride in bytes (n*8)
        mov     %rdx, %r13                   # sweep source      (starts as A)
        mov     %rcx, %r14                   # sweep destination (starts as B)

        add     %r12, %r12                   # 2 sweeps per time step

        .p2align 4
.Lsweep:
        # per-sweep row pointers:
        #   r8 = src row i-1, r9 = src row i, r10 = src row i+1, r11 = dst row i
        mov     %r13, %r8                    # row 0
        lea     (%r13,%rbx),   %r9           # row 1
        lea     (%r13,%rbx,2), %r10          # row 2
        lea     (%r14,%rbx),   %r11          # dst row 1
        mov     %r15, %rsi
        sub     $2, %rsi                     # number of interior rows = n-2

        .p2align 4
.Lrow:
        mov     $1, %rcx                     # j = 1
        lea     -5(%r15), %rdx               # last vector start column: n-5
        jmp     .Lvtest
        .p2align 4
.Lvec:                                  # 4 columns per iteration
        vmovupd (%r9,%rcx,8),  %ymm0         # A[i][j .. j+3]        (center)
        vmovupd -8(%r9,%rcx,8), %ymm1        # A[i][j-1 .. j+2]      (left)
        vmovupd 8(%r9,%rcx,8), %ymm2         # A[i][j+1 .. j+4]      (right)
        vmovupd (%r10,%rcx,8), %ymm3         # A[i+1][j .. j+3]      (down)
        vmovupd (%r8,%rcx,8),  %ymm4         # A[i-1][j .. j+3]      (up)
        vaddpd  %ymm1, %ymm0, %ymm0          # c + l
        vaddpd  %ymm2, %ymm0, %ymm0          #     + r
        vaddpd  %ymm3, %ymm0, %ymm0          #     + A[i+1][j]
        vaddpd  %ymm4, %ymm0, %ymm0          #     + A[i-1][j]
        vmulpd  %ymm15, %ymm0, %ymm0         #     * 0.2
        vmovupd %ymm0, (%r11,%rcx,8)
        add     $4, %rcx
.Lvtest:
        cmp     %rdx, %rcx                   # while (j <= n-5)
        jle     .Lvec

        lea     -2(%r15), %rdx               # last interior column: n-2
        jmp     .Lstest
        .p2align 4
.Lscl:                                  # scalar remainder (at most 3 columns)
        vmovsd  (%r9,%rcx,8),  %xmm0         # center
        vmovsd  -8(%r9,%rcx,8), %xmm1        # left
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  8(%r9,%rcx,8), %xmm1         # right
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r10,%rcx,8), %xmm1         # down  (A[i+1][j])
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  (%r8,%rcx,8),  %xmm1         # up    (A[i-1][j])
        vaddsd  %xmm1, %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rcx,8)
        add     $1, %rcx
.Lstest:
        cmp     %rdx, %rcx                   # while (j <= n-2)
        jle     .Lscl

        add     %rbx, %r8                    # advance all row pointers one row
        add     %rbx, %r9
        add     %rbx, %r10
        add     %rbx, %r11
        dec     %rsi
        jnz     .Lrow

        xchg    %r13, %r14                   # swap roles -> second sweep (B->A)
        dec     %r12
        jnz     .Lsweep

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
