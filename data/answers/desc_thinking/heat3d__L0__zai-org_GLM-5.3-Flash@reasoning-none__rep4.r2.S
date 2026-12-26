# =============================================================================
#  heat3d(long tsteps, long n, double *A, double *B)   -- x86-64, SysV, AT&T
#
#  7-point stencil heat equation over an n x n x n grid,
#  element (i,j,k) at X[((i*n)+j)*n + k].  Each reference time step is:
#      B = stencil(A)  then  A = stencil(B)   (interior 1..n-2 only;
#                                              boundaries of both are fixed)
#
#  Implemented as one sweep routine dst = stencil(src); the sweep is executed
#  2*tsteps times (two half-steps per reference time step) and the src/dst
#  pointers are swapped after every sweep, so the final contents land back in
#  the original arrays.
#
#  Vectorization: 4 doubles per ymm along the fastest index k (scalar tail).
#  The FP evaluation order mirrors the C source exactly (IEEE double,
#  left-to-right, no FMA, no reassociation).  Only AVX instructions are used.
#
#  Register map:
#    rdi  sweeps left (2*tsteps)           r8  src base     r9  dst base
#    rsi  planes (i) left in this sweep    (%rsp) rows (j) left in this plane
#    rbx  M = n-2 interior count           r10 k index
#    r11  M-2 full-vector bound (chunk active while k < r11, i.e. k+3 <= M)
#    r12  8*n*n plane stride               r13 8*n row stride
#    rax pC  A(i,j)     rdx pIp A(i+1,j)   rbp pIm A(i-1,j)
#    r14 pJp A(i,j+1)   r15 pJm A(i,j-1)   rcx pD  B(i,j)
#    ymm15 4-lane broadcast of 0.125
# =============================================================================

        .section .rodata
        .p2align 4
.Leighth:
        .double 0.125, 0.125, 0.125, 0.125

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function
heat3d:
        endbr64
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp               # [rsp] = rows-left counter of the j loop

        mov     %rdx, %r8               # r8 = src = A
        mov     %rcx, %r9               # r9 = dst = B
        lea     -2(%rsi), %rbx          # rbx = M = n-2 (interior width)
        lea     -2(%rbx), %r11          # r11 = M-2: full-vector k bound
                                        # (must be initialized before the very
                                        #  first k loop -- r11 holds the bound
                                        #  on every entry into .Ljloop)
        mov     %rsi, %rax
        imul    %rax, %rax              # n*n
        shl     $3, %rax
        mov     %rax, %r12              # r12 = 8*n*n  (stride between i-planes)
        mov     %rsi, %r13
        shl     $3, %r13                # r13 = 8*n    (stride between rows)

        vmovupd .Leighth(%rip), %ymm15  # four lanes of 0.125

        add     %rdi, %rdi              # sweep count = 2*tsteps
        test    %rdi, %rdi              # defensive: tsteps == 0 -> nothing to do
        jz      .Ldone

.Lphase:                                # one sweep: dst(r9) = stencil(src(r8))
# ----- anchor the six streams at the base of row (1,1) -----
        lea     (%r8,%r13,1), %rbp      # pIm -> A row (i-1, j) = (0, 1)
        lea     (%r8,%r12,1), %r15      # pJm -> A row (i, j-1) = (1, 0)
        lea     (%rbp,%r12,1), %rax     # pC  -> A row (i, j)   = (1, 1)
        lea     (%rax,%r12,1), %rdx     # pIp -> A row (i+1, j) = (2, 1)
        lea     (%rax,%r13,1), %r14     # pJp -> A row (i, j+1) = (1, 2)
        lea     (%r9,%r12,1), %rcx
        lea     (%rcx,%r13,1), %rcx     # pD  -> dst row (1, 1)
        mov     %rbx, %rsi              # planes left = M

.Liloop:
        mov     %rbx, (%rsp)            # rows left in this plane = M
.Ljloop:
        mov     $1, %r10                # k = 1
        cmp     %r11, %r10              # any full-vector chunk?  (k < M-2)
        jge     .Lktail
.Lfull:                                 # ---- 4-wide vector chunk: k..k+3 ----
        vmovupd (%rax,%r10,8), %ymm0    # c   = A[i,j,k..k+3]
        vaddpd  %ymm0, %ymm0, %ymm1     # 2c  (exact)
        vmovupd (%rdx,%r10,8), %ymm2    # A[i+1]
        vsubpd  %ymm1, %ymm2, %ymm2
        vmovupd (%rbp,%r10,8), %ymm3    # A[i-1]
        vaddpd  %ymm3, %ymm2, %ymm2
        vmulpd  %ymm15, %ymm2, %ymm2    # t1 = .125*(A[i+1]-2c+A[i-1])
        vmovupd (%r14,%r10,8), %ymm4    # A[j+1]
        vsubpd  %ymm1, %ymm4, %ymm4
        vmovupd (%r15,%r10,8), %ymm5    # A[j-1]
        vaddpd  %ymm5, %ymm4, %ymm4
        vmulpd  %ymm15, %ymm4, %ymm4    # t2 = .125*(A[j+1]-2c+A[j-1])
        vmovupd 8(%rax,%r10,8), %ymm5   # A[k+1]
        vsubpd  %ymm1, %ymm5, %ymm5
        vmovupd -8(%rax,%r10,8), %ymm3  # A[k-1]
        vaddpd  %ymm3, %ymm5, %ymm5
        vmulpd  %ymm15, %ymm5, %ymm5    # t3 = .125*(A[k+1]-2c+A[k-1])
        vaddpd  %ymm2, %ymm4, %ymm6     # t1 + t2
        vaddpd  %ymm5, %ymm6, %ymm6     # + t3
        vaddpd  %ymm0, %ymm6, %ymm6     # + c
        vmovupd %ymm6, (%rcx,%r10,8)    # store dst[i,j,k..k+3]
        add     $4, %r10
        cmp     %r11, %r10              # k < M-2 -> next chunk
        jl      .Lfull
.Lktail:                                # ---- scalar remainder (0..3 elements) ----
        cmp     %rbx, %r10              # k > M -> no remainder
        jg      .Lrowdone
.Ltail:
        vmovsd  (%rax,%r10,8), %xmm0    # c
        vaddsd  %xmm0, %xmm0, %xmm1
        vmovsd  (%rdx,%r10,8), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vmovsd  (%rbp,%r10,8), %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmulsd  %xmm15, %xmm2, %xmm2
        vmovsd  (%r14,%r10,8), %xmm4
        vsubsd  %xmm1, %xmm4, %xmm4
        vmovsd  (%r15,%r10,8), %xmm5
        vaddsd  %xmm5, %xmm4, %xmm4
        vmulsd  %xmm15, %xmm4, %xmm4
        vmovsd  8(%rax,%r10,8), %xmm5
        vsubsd  %xmm1, %xmm5, %xmm5
        vmovsd  -8(%rax,%r10,8), %xmm3
        vaddsd  %xmm3, %xmm5, %xmm5
        vmulsd  %xmm15, %xmm5, %xmm5
        vaddsd  %xmm2, %xmm4, %xmm6
        vaddsd  %xmm5, %xmm6, %xmm6
        vaddsd  %xmm0, %xmm6, %xmm6
        vmovsd  %xmm6, (%rcx,%r10,8)
        inc     %r10
        cmp     %rbx, %r10              # k <= M -> next element
        jle     .Ltail
.Lrowdone:                              # advance all six streams one row (j+1)
        add     %r13, %rax
        add     %r13, %rdx
        add     %r13, %rbp
        add     %r13, %r14
        add     %r13, %r15
        add     %r13, %rcx
        decq    (%rsp)
        jnz     .Ljloop
# last row of the plane: pointers sit on row (i, n-1);
# row (i+1, 1) is exactly two more j-strides away (linear row arithmetic makes
# the wrap over the plane boundary fall out automatically).
        lea     (%r13,%r13,1), %r11
        add     %r11, %rax
        add     %r11, %rdx
        add     %r11, %rbp
        add     %r11, %r14
        add     %r11, %r15
        add     %r11, %rcx
        lea     -2(%rbx), %r11          # restore the full-chunk k bound
        dec     %rsi
        jnz     .Liloop

        xchg    %r8, %r9                # swap src/dst for the next half-step
        dec     %rdi
        jnz     .Lphase

.Ldone:
        vzeroupper
        add     $16, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   heat3d, .-heat3d
