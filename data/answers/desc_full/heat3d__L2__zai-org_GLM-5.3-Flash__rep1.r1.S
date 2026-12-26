# ---------------------------------------------------------------------------
# heat3d(long tsteps, long n, double *A, double *B)
#
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Performs tsteps steps of the 7-point 3-D heat stencil:
#   B(i,j,k) = 0.25*A(i,j,k) + 0.125*(sum of 6 neighbours)
# then A is updated the same way from B. Only interior points
# 1 <= i,j,k <= n-2 are written.
#
# Register usage:
#   rbx : total number of passes (2*tsteps), down counter
#   rbp : n
#   r10 : 8*n      (byte size of one row step)
#   r11 : 8*n*n    (byte size of one i-plane step)
#   rcx : source array base, rdx : destination array base (swapped per pass)
#   r12 : pointer to center (i,  j,   k)
#   r13 : pointer to (i, j-1, k)
#   r14 : pointer to (i, j+1, k)
#   r15 : pointer to (i-1, j, k)
#   rdi : pointer to (i+1, j, k)
#   r8  : pointer to destination center
#   rax : k loop counters, rsi : j down-counter, r9 : i down-counter
#   ymm14 = 0.125 broadcast, ymm15 = 0.25 broadcast
# ---------------------------------------------------------------------------
        .text
        .globl  heat3d
        .p2align 4
        .type   heat3d, @function
heat3d:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              # tsteps
        shlq    $1, %rbx                # two sweeps per time step
        movq    %rsi, %rbp              # n
        movq    %rsi, %r10
        shlq    $3, %r10                # r10 = 8*n
        movq    %r10, %r11
        imulq   %rsi, %r11              # r11 = 8*n*n

        xchgq   %rcx, %rdx              # rcx = A (src), rdx = B (dst)

        vmovups const_c125(%rip), %ymm14
        vmovups const_c025(%rip), %ymm15

.Lpass:
        # source/destination row pointers of (i=1, j=1, k=1)
        lea     (%rcx,%r11), %r12       # &src[1][0][0]
        addq    %r10, %r12              # &src[1][1][0]
        addq    $8,  %r12               # p_cc -> src(1,1,1)
        lea     (%rdx,%r11), %r8
        addq    %r10, %r8
        addq    $8,  %r8                # p_d  -> dst(1,1,1)
        movq    %rbp, %r9
        subq    $2,  %r9                # number of i rows = n-2

.Liloop:
        movq    %r12, %r13
        subq    %r10, %r13              # p_jm -> (i,j-1,k)
        movq    %r12, %r14
        addq    %r10, %r14              # p_jp -> (i,j+1,k)
        movq    %r12, %r15
        subq    %r11, %r15              # p_im -> (i-1,j,k)
        movq    %r12, %rdi
        addq    %r11, %rdi              # p_ip -> (i+1,j,k)
        movq    %rbp, %rsi
        subq    $2,  %rsi               # number of j rows = n-2

.Lj:
        # ---- k sweep over interior of row (i,j) ----
        movq    %rbp, %rax
        subq    $2,  %rax               # m = n-2 interior points
        shrq    $2,  %rax               # full 4-lane vectors
        testq   %rax, %rax
        je      .Lksca
        .p2align 4
.Lkvec:
        vmovupd -8(%r12), %ymm0         # A(i,j,k-1)
        vaddpd  8(%r12), %ymm0, %ymm0   # + A(i,j,k+1)
        vaddpd  (%r13), %ymm0, %ymm0    # + A(i,j-1,k)
        vaddpd  (%r14), %ymm0, %ymm0    # + A(i,j+1,k)
        vaddpd  (%r15), %ymm0, %ymm0    # + A(i-1,j,k)
        vaddpd  (%rdi), %ymm0, %ymm0    # + A(i+1,j,k)
        vmulpd  %ymm14, %ymm0, %ymm0    # * 0.125
        vmulpd  (%r12), %ymm15, %ymm1   # A(i,j,k) * 0.25
        vaddpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r8)

        addq    $32, %r12
        addq    $32, %r13
        addq    $32, %r14
        addq    $32, %r15
        addq    $32, %rdi
        addq    $32, %r8
        decq    %rax
        jnz     .Lkvec

.Lksca:
        movq    %rbp, %rax
        subq    $2,  %rax
        andq    $3,  %rax               # scalar remainder of k range
        testq   %rax, %rax
        je      .Ljnext
.Lkend:
        vmovsd  -8(%r12), %xmm0         # A(i,j,k-1)
        vaddsd  8(%r12), %xmm0, %xmm0   # + A(i,j,k+1)
        vaddsd  (%r13), %xmm0, %xmm0    # + A(i,j-1,k)
        vaddsd  (%r14), %xmm0, %xmm0    # + A(i,j+1,k)
        vaddsd  (%r15), %xmm0, %xmm0    # + A(i-1,j,k)
        vaddsd  (%rdi), %xmm0, %xmm0    # + A(i+1,j,k)
        vmulsd  %xmm14, %xmm0, %xmm0    # * 0.125
        vmulsd  (%r12), %xmm15, %xmm1   # A(i,j,k) * 0.25
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r8)

        addq    $8, %r12
        addq    $8, %r13
        addq    $8, %r14
        addq    $8, %r15
        addq    $8, %rdi
        addq    $8, %r8
        decq    %rax
        jnz     .Lkend

.Ljnext:
        # advance all six row pointers by one j row (to k=1 position):
        # pointers currently sit at (i,j,n-1); next row's k=1 element
        # is 8n + 8 - 8(n-1) = 16 bytes further.
        addq    $16, %r12
        addq    $16, %r13
        addq    $16, %r14
        addq    $16, %r15
        addq    $16, %rdi
        addq    $16, %r8
        decq    %rsi
        jnz     .Lj

        # advance to next i row: from (i, n-1, k=1) to (i+1, 1, k=1).
        # byte difference = 8n^2 + 8n + 8 - (i.. + 8n*(n-1) + 8) = 16n
        # = 2 * r10.
        addq    %r10, %r12
        addq    %r10, %r12
        addq    %r10, %r8
        addq    %r10, %r8
        decq    %r9
        jnz     .Liloop

        xchgq   %rcx, %rdx              # swap: sweep now goes from B back to A
        decq    %rbx
        jnz     .Lpass

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   heat3d, .-heat3d

        .section .rodata
        .p2align 5
const_c125:
        .double 0.125, 0.125, 0.125, 0.125
const_c025:
        .double 0.25, 0.25, 0.25, 0.25
