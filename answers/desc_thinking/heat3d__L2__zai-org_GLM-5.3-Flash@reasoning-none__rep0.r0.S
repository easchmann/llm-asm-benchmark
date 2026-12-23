# =============================================================================
#  heat3d(long tsteps, long n, double *A, double *B)
#
#  Runs `tsteps` time steps of the explicit 3-D heat equation stencil over the
#  interior points 1 <= i,j,k <= n-2 (element (i,j,k) sits at index
#  (i*n + j)*n + k):
#
#      B[i][j][k] = A[i][j][k]
#          + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
#          + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
#          + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
#
#  followed by the identical update from B back into A.  Boundary elements of
#  both arrays are never written; each time step is a full A->B sweep followed
#  by a full B->A sweep (source/destination arrays are simply swapped).
#
#  GNU assembler, AT&T syntax, x86-64 System V ABI, Linux.
#  Uses AVX / AVX2 only (no AVX-512), no external function calls.
#
#  Register map:
#      r8  : sweeps remaining (2*tsteps)         r9  : -8n
#      r10 : 8*n   (j stride, bytes)             r11 : 8*n*n (i stride, bytes)
#      r12 : current source array base           r13 : current destination base
#      rbp : n-2 (interior points per axis)      r15 : -8*n*n
#      rbx : planes(i) remaining   r14 : rows(j) remaining
#      rdx : center source pointer  rsi : matching destination pointer
#      rcx : vector limit  rdi : scalar-tail limit
#      ymm15 : 0.125 constant
#
#  The per-element operation order (sub/add/mul/add) follows the Evaluation
#  order of the canonical reference implementation, so results are identical
#  to a plain scalar C kernel compiled without FMA contraction.
# =============================================================================

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        # ---------------- decode arguments -------------------------------
        lea     (%rdi,%rdi), %r8        # r8 = 2*tsteps (two sweeps per step)
        mov     %rdx, %r12              # r12 = source array (A for 1st sweep)
        mov     %rcx, %r13              # r13 = destination array (B for 1st)

        mov     %rsi, %r10
        shl     $3, %r10                # r10 = 8*n      (j stride, bytes)
        mov     %rsi, %r11
        imul    %rsi, %r11
        shl     $3, %r11                # r11 = 8*n*n    (i stride, bytes)
        lea     -2(%rsi), %rbp          # rbp = n-2      (interior count/axis)

        mov     %r10, %r9
        neg     %r9                     # r9  = -8*n
        mov     %r11, %r15
        neg     %r15                    # r15 = -8*n*n

        # ---------------- ymm15 = 0.125 broadcast ------------------------
        movabs  $0x3fc0000000000000, %rax   # 0.125 = 2^-3
        vmovq   %rax, %xmm15
        vbroadcastsd %xmm15, %ymm15

.Lpass:                                 # one full sweep: array r12 -> array r13
        # centre pointers at (i,j,k) = (1,1,1)
        lea     8(%r12,%r11), %rdx
        add     %r10, %rdx              # rdx = &src[1][1][1]
        lea     8(%r13,%r11), %rsi
        add     %r10, %rsi              # rsi = &dst[1][1][1]

        mov     %rbp, %rbx              # n-2 planes (i)
.Lplane:
        mov     %rbp, %r14              # n-2 rows (j)
.Lrow:
        # rcx = last possible full-vector start (k <= n-5)
        # rdi = last interior element        (k =  n-2)
        lea     -48(%rdx,%r10), %rcx
        lea     -24(%rdx,%r10), %rdi
        cmp     %rcx, %rdx
        ja      .Ltail

        .p2align 4
.Lvec:                                  # vector: process k .. k+3
        vmovupd (%rdx), %ymm0           # A[i][j][k ..]
        vmovupd 8(%rdx), %ymm1          # A[i][j][k+1 ..]
        vmovupd -8(%rdx), %ymm2         # A[i][j][k-1 ..]
        vmovupd (%rdx,%r10), %ymm3      # A[i][j+1][k ..]
        vmovupd (%rdx,%r9),  %ymm4      # A[i][j-1][k ..]
        vmovupd (%rdx,%r11), %ymm5      # A[i+1][j][k ..]
        vmovupd (%rdx,%r15), %ymm6      # A[i-1][j][k ..]

        vaddpd  %ymm0, %ymm0, %ymm7     # 2 * center
        vsubpd  %ymm7, %ymm5, %ymm5     # A[i+1] - 2*c
        vaddpd  %ymm6, %ymm5, %ymm5     # + A[i-1]  -> D_i
        vsubpd  %ymm7, %ymm3, %ymm3     # A[j+1] - 2*c
        vaddpd  %ymm4, %ymm3, %ymm3     # + A[j-1]  -> D_j
        vsubpd  %ymm7, %ymm1, %ymm1     # A[k+1] - 2*c
        vaddpd  %ymm2, %ymm1, %ymm1     # + A[k-1]  -> D_k

        vmulpd  %ymm15, %ymm5, %ymm5    # 0.125 * D_i
        vmulpd  %ymm15, %ymm3, %ymm3    # 0.125 * D_j
        vmulpd  %ymm15, %ymm1, %ymm1    # 0.125 * D_k

        vaddpd  %ymm3, %ymm5, %ymm5     # sum D's
        vaddpd  %ymm1, %ymm5, %ymm5
        vaddpd  %ymm0, %ymm5, %ymm5     # + A[i][j][k]

        vmovupd %ymm5, (%rsi)
        add     $32, %rdx
        add     $32, %rsi
        cmp     %rcx, %rdx
        jbe     .Lvec

.Ltail:
        cmp     %rdi, %rdx
        ja      .Lrowend
.Lscl:                                  # scalar tail: exact same arithmetic
        vmovsd  (%rdx), %xmm0           # A[i][j][k]
        vmovsd  8(%rdx), %xmm1
        vmovsd  -8(%rdx), %xmm2
        vmovsd  (%rdx,%r10), %xmm3
        vmovsd  (%rdx,%r9),  %xmm4
        vmovsd  (%rdx,%r11), %xmm5
        vmovsd  (%rdx,%r15), %xmm6

        vaddsd  %xmm0, %xmm0, %xmm7     # 2 * center
        vsubsd  %xmm7, %xmm5, %xmm5
        vaddsd  %xmm6, %xmm5, %xmm5     # D_i
        vsubsd  %xmm7, %xmm3, %xmm3
        vaddsd  %xmm4, %xmm3, %xmm3     # D_j
        vsubsd  %xmm7, %xmm1, %xmm1
        vaddsd  %xmm2, %xmm1, %xmm1     # D_k

        vmulsd  %xmm15, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm3, %xmm3
        vmulsd  %xmm15, %xmm1, %xmm1

        vaddsd  %xmm3, %xmm5, %xmm5
        vaddsd  %xmm1, %xmm5, %xmm5
        vaddsd  %xmm0, %xmm5, %xmm5

        vmovsd  %xmm5, (%rsi)
        add     $8, %rdx
        add     $8, %rsi
        cmp     %rdi, %rdx
        jbe     .Lscl

.Lrowend:
        add     $16, %rdx               # (r14 done) advance to k=1 of next row
        add     $16, %rsi
        dec     %r14
        jnz     .Lrow

        lea     (%rdx,%r10,2), %rdx     # advance to k=1, j=1 of next plane
        lea     (%rsi,%r10,2), %rsi
        dec     %rbx
        jnz     .Lplane

        xchg    %r12, %r13              # sweep done: swap source/destination
        dec     %r8
        jnz     .Lpass

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret

        .size   heat3d, .-heat3d
        .section .note.GNU-stack,"",@progbits
