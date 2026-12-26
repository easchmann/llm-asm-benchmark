# ---------------------------------------------------------------------------
# void heat3d(long tsteps, long n, double *A, double *B)
#
# tsteps explicit sweeps of the 3-D heat stencil over 1 <= i,j,k <= n-2:
#   pass 1: B(i,j,k) = A(i,j,k) + 0.125*(D_i + D_j + D_k)
#   pass 2: A(i,j,k) = B(i,j,k) + 0.125*(D_i + D_j + D_k)
# with D_x = x(+1) - 2*c + x(-1)  (c = centre value), evaluated left to right
# exactly as written in the formula.  Boundary elements are never written
# (only read as neighbours).
#
# GNU as / AT&T syntax / System V AMD64 / Linux.  Leaf function, no calls.
# Uses AVX (256-bit) for the inner k loop (4 doubles per iteration);
# the scalar remainder (up to 3 points per row) uses AVX scalar ops.
#
# Register map:
#   rdx/rcx : source / destination array base (xchg between passes)
#   r11     : remaining pass count (2*tsteps)
#   r12     : 8*n*n  (i-stride, bytes)      r13 : 8*n (j-stride, bytes)
#   r8      : -8*n*n                        r9  : -8*n
#   rax     : 8*n-16  (byte offset of k = n-2, last interior k)
#   rdi     : 8*n-40  (largest valid 4-wide chunk offset: chunk k..k+3 <= n-2)
#   rbx     : i byte offset (n-2 .. 1),  rbp : j byte offset (n-2 .. 1)
#   r14/r15 : &src[i][j][0] / &dst[i][j][0]
#   r10     : k byte offset,  rsi : address scratch
#   ymm15   : broadcast 0.125
# ---------------------------------------------------------------------------

        .text
        .globl  heat3d
        .type   heat3d, @function
        .p2align 4
heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp               # [rsp]   = (n-2)*8*n   (j bound)
                                        # [rsp+8] = (n-2)*8*n*n (i bound)

        mov     %rdi, %r11
        add     %r11, %r11              # r11 = 2*tsteps passes

        mov     %rsi, %r12
        imul    %rsi, %r12
        shl     $3, %r12                # r12 = 8*n*n
        mov     %rsi, %r13
        shl     $3, %r13                # r13 = 8*n
        mov     %r12, %r8
        neg     %r8                     # r8 = -8*n*n
        mov     %r13, %r9
        neg     %r9                     # r9 = -8*n
        mov     %r13, %rax
        sub     $16, %rax               # rax = 8*n-16
        lea     -24(%rax), %rdi         # rdi = 8*n-40

        mov     %rsi, %r10
        sub     $2, %r10
        imul    %r12, %r10
        mov     %r10, 8(%rsp)           # i bound = (n-2)*8*n*n
        mov     %rsi, %r10
        sub     $2, %r10
        imul    %r13, %r10
        mov     %r10, (%rsp)            # j bound = (n-2)*8*n

        vbroadcastsd .LC125(%rip), %ymm15

        .p2align 4
.Lpass_loop:
        mov     8(%rsp), %rbx           # rdx=src, rcx=dst; i = n-2 down to 1
.Li_loop:
        mov     (%rsp), %rbp            # j = n-2 down to 1
.Lj_loop:
        lea     (%rdx,%rbx), %r14
        add     %rbp, %r14              # r14 = &src[i][j][0]
        lea     (%rcx,%rbx), %r15
        add     %rbp, %r15              # r15 = &dst[i][j][0]

        mov     $8, %r10                # r10 = 8*k, starting at k = 1
        cmp     %rdi, %r10
        jg      .Ltail_loop

        .p2align 4
.Lvec_body:                             # ---- 4 doubles: k .. k+3 ----
        vmovupd (%r14,%r10), %ymm1      # c
        vaddpd  %ymm1, %ymm1, %ymm0     # 2c
        lea     (%r14,%r12), %rsi
        vmovupd (%rsi,%r10), %ymm2      # A[i+1][j][k..]
        vsubpd  %ymm0, %ymm2, %ymm2     # A[i+1] - 2c
        lea     (%r14,%r8), %rsi
        vaddpd  (%rsi,%r10), %ymm2, %ymm2      # + A[i-1]  => D_i
        lea     (%r14,%r13), %rsi
        vmovupd (%rsi,%r10), %ymm3      # A[i][j+1][k..]
        vsubpd  %ymm0, %ymm3, %ymm3
        lea     (%r14,%r9), %rsi
        vaddpd  (%rsi,%r10), %ymm3, %ymm3      # => D_j
        vmovupd 8(%r14,%r10), %ymm4     # A[i][j][k+1..]
        vsubpd  %ymm0, %ymm4, %ymm4
        vaddpd  -8(%r14,%r10), %ymm4, %ymm4    # => D_k
        vaddpd  %ymm3, %ymm2, %ymm2     # D_i + D_j
        vaddpd  %ymm4, %ymm2, %ymm2     # + D_k
        vmulpd  %ymm15, %ymm2, %ymm2    # * 0.125
        vaddpd  %ymm1, %ymm2, %ymm2     # + c
        vmovupd %ymm2, (%r15,%r10)      # store B[i][j][k..k+3]
        add     $32, %r10
        cmp     %rdi, %r10
        jle     .Lvec_body

.Ltail_loop:                            # ---- last <=3 interior points ----
        cmp     %rax, %r10              # k <= n-2 ?
        jg      .Lrow_done
.Ltail_body:
        vmovsd  (%r14,%r10), %xmm1       # c
        vaddsd  %xmm1, %xmm1, %xmm0      # 2c
        lea     (%r14,%r12), %rsi
        vmovsd  (%rsi,%r10), %xmm2       # A[i+1]
        vsubsd  %xmm0, %xmm2, %xmm2      # A[i+1] - 2c
        lea     (%r14,%r8), %rsi
        vaddsd  (%rsi,%r10), %xmm2, %xmm2      # + A[i-1]  => D_i
        lea     (%r14,%r13), %rsi
        vmovsd  (%rsi,%r10), %xmm3
        vsubsd  %xmm0, %xmm3, %xmm3
        lea     (%r14,%r9), %rsi
        vaddsd  (%rsi,%r10), %xmm3, %xmm3      # => D_j
        vmovsd  8(%r14,%r10), %xmm4
        vsubsd  %xmm0, %xmm4, %xmm4
        vaddsd  -8(%r14,%r10), %xmm4, %xmm4    # => D_k
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm4, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r15,%r10)
        add     $8, %r10
        cmp     %rax, %r10
        jle     .Ltail_body

.Lrow_done:
        sub     %r13, %rbp              # j -= 1
        jnz     .Lj_loop
        sub     %r12, %rbx              # i -= 1
        jnz     .Li_loop
        xchg    %rdx, %rcx              # swap source/destination for next pass
        dec     %r11
        jnz     .Lpass_loop

        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 3
.LC125:
        .double 0.125
