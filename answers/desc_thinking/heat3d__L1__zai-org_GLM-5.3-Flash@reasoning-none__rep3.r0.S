# =============================================================================
# void heat3d(long tsteps, long n, double *A, double *B)
#
# 7-point 3D stencil, two lattice sweeps per time step:
#   B[i][j][k] = A[i][j][k]
#                + 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
#                + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
#                + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1]);
#   then A[i][j][k] = same expression with B as source.
# Only interior points 1..n-2 are written; boundaries of A and B stay fixed.
#
# Element (i,j,k) is at byte offset 8*((i*n + j)*n + k) = 8n^2*i + 8n*j + 8k.
#
# GNU as, AT&T syntax, x86-64 System V.  AVX (VEX.128/256) only, no AVX-512.
# Leaf function: no calls, no reads/writes outside A and B.
#
# The FP op sequence per lane (c+c; sub; add; *0.125; c+t_i+t_j+t_k) mirrors
# the C expression evaluation order exactly, so every lane (vector or scalar
# tail path) yields bit-identical results to the scalar formula.
# =============================================================================

        .text
        .p2align 4
        .globl  heat3d
        .type   heat3d, @function

# ----------------------------------------------------------------------------
# macro SWEEP src, dst : one full interior pass, dst[i,j,k] <- stencil(src).
# \src/\dst are the array base registers; both are only read, never written.
#
# Six pointers are advanced by identical amounts everywhere, so their mutual
# offsets 0, +-8n, +-8n^2, (dst - src) remain constant for the whole pass:
#     %rbx = Rp  : element (i,j,k)          %r13 = Rd  : same k in dst
#     %r12 = Rjm : (i, j-1, k)              %rbp = Rjp : (i, j+1, k)
#     %r14 = Rim : (i-1, j, k)              %r15 = Rip : (i+1, j, k)
# Loop structure:
#     planes i = 1..n-2 (plane advance: all pointers += 16n)
#       rows j = 1..n-2  (row advance: all pointers += 16)
#         k: 4-lane AVX vectors, then <=3 scalar tail elements
# Auxiliary (set once before the timestep loop):
#     %r8 = 32*floor((n-2)/4)   bytes of full vectors per row
#     %r9 = 8*((n-2)&3)         bytes of scalar tail per row
#     %r10 = 16n                plane stride adjustment
#     %r11 = 8n(n-2)            pointer growth over one plane's rows
#     %rsi = n (read only)      %ymm15 = 0.125 (read only)
# Stack slots:  (%rsp)   = planes remaining in this sweep
#               8(%rsp)  = value Rp takes at the end of current plane
# ----------------------------------------------------------------------------
        .macro  SWEEP src, dst
        mov     %rsi, %r13
        imul    %rsi, %r13
        shl     $3, %r13                    # 8n^2
        mov     %rsi, %r14
        shl     $3, %r14                    # 8n
        lea     (\src,%r13,1), %rbx         # src + 8n^2
        lea     8(%rbx,%r14,1), %rbx        # Rp = src + 8(n^2+n+1) -> (1,1,1)
        lea     8(\src,%r13,1), %r12        # Rjm = (1,0,1)
        lea     (%rbx,%r14,1), %rbp         # Rjp = Rp + 8n
        lea     8(\src,%r14,1), %r14        # Rim = src + 8(n+1) -> (0,1,1)
        lea     (%rbx,%r13,1), %r15         # Rip = Rp + 8n^2
        mov     %rbx, %r13
        sub     \src, %r13                  # Rp - src = 8(n^2+n+1)
        lea     (%r13,\dst,1), %r13         # Rd = dst + 8(n^2+n+1) -> (1,1,1)
        lea     (%rbx,%r11,1), %rax         # Rp value at end of plane 1
        mov     %rax, 8(%rsp)
        lea     -2(%rsi), %rax
        mov     %rax, (%rsp)                # plane counter = n-2
1:      lea     (%rbx,%r8,1), %rax          # end of vector part of this row
2:      cmp     %rax, %rbx
        jae     3f
        vmovupd (%rbx), %ymm0               # center
        vmovupd -8(%rbx), %ymm1             # A[i][j][k-1]
        vmovupd 8(%rbx), %ymm2              # A[i][j][k+1]
        vmovupd (%r12), %ymm3               # A[i][j-1][k]
        vmovupd (%rbp), %ymm4               # A[i][j+1][k]
        vmovupd (%r14), %ymm5               # A[i-1][j][k]
        vmovupd (%r15), %ymm6               # A[i+1][j][k]
        vaddpd  %ymm0, %ymm0, %ymm7         # 2*center
        vsubpd  %ymm7, %ymm6, %ymm8         # A[i+1][j][k] - 2c
        vaddpd  %ymm5, %ymm8, %ymm8         #            + A[i-1][j][k]
        vmulpd  %ymm15, %ymm8, %ymm8        # i-term * 0.125
        vsubpd  %ymm7, %ymm4, %ymm9         # A[i][j+1][k] - 2c
        vaddpd  %ymm3, %ymm9, %ymm9         #            + A[i][j-1][k]
        vmulpd  %ymm15, %ymm9, %ymm9        # j-term * 0.125
        vsubpd  %ymm7, %ymm2, %ymm10        # A[i][j][k+1] - 2c
        vaddpd  %ymm1, %ymm10, %ymm10       #            + A[i][j][k-1]
        vmulpd  %ymm15, %ymm10, %ymm10      # k-term * 0.125
        vaddpd  %ymm0, %ymm8, %ymm11        # c + i-term
        vaddpd  %ymm9, %ymm11, %ymm11       #   + j-term
        vaddpd  %ymm10, %ymm11, %ymm11      #   + k-term
        vmovupd %ymm11, (%r13)
        add     $32, %rbx
        add     $32, %rbp
        add     $32, %r12
        add     $32, %r14
        add     $32, %r15
        add     $32, %r13
        jmp     2b
3:      lea     (%rbx,%r9,1), %rax          # end of scalar part of this row
4:      cmp     %rax, %rbx
        jae     5f
        vmovsd  (%rbx), %xmm0
        vmovsd  -8(%rbx), %xmm1
        vmovsd  8(%rbx), %xmm2
        vmovsd  (%r12), %xmm3
        vmovsd  (%rbp), %xmm4
        vmovsd  (%r14), %xmm5
        vmovsd  (%r15), %xmm6
        vaddsd  %xmm0, %xmm0, %xmm7
        vsubsd  %xmm7, %xmm6, %xmm8
        vaddsd  %xmm5, %xmm8, %xmm8
        vmulsd  %xmm15, %xmm8, %xmm8
        vsubsd  %xmm7, %xmm4, %xmm9
        vaddsd  %xmm3, %xmm9, %xmm9
        vmulsd  %xmm15, %xmm9, %xmm9
        vsubsd  %xmm7, %xmm2, %xmm10
        vaddsd  %xmm1, %xmm10, %xmm10
        vmulsd  %xmm15, %xmm10, %xmm10
        vaddsd  %xmm0, %xmm8, %xmm11
        vaddsd  %xmm9, %xmm11, %xmm11
        vaddsd  %xmm10, %xmm11, %xmm11
        vmovsd  %xmm11, (%r13)
        add     $8, %rbx
        add     $8, %rbp
        add     $8, %r12
        add     $8, %r14
        add     $8, %r15
        add     $8, %r13
        jmp     4b
5:      add     $16, %rbx                   # move every pointer from (row,k=n-1)
        add     $16, %rbp                   # to (row+1,k=1)
        add     $16, %r12
        add     $16, %r14
        add     $16, %r15
        add     $16, %r13
        cmp     8(%rsp), %rbx               # all rows of this plane done?
        jne     1b
        add     %r10, %rbx                  # (i,j=n,k=1) -> (i+1,j=1,k=1)
        add     %r10, %rbp
        add     %r10, %r12
        add     %r10, %r14
        add     %r10, %r15
        add     %r10, %r13
        lea     (%rbx,%r11,1), %rax         # row-end value for the next plane
        mov     %rax, 8(%rsp)
        decq    (%rsp)
        jnz     1b                          # next plane of this sweep
        .endm

# ----------------------------------------------------------------------------
heat3d:                                     # %rdi=tsteps %rsi=n %rdx=A %rcx=B
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $16, %rsp                   # (%rsp)=plane ctr, 8(%rsp)=row limit

        mov     %rsi, %r10                  # r10 = 16n
        shl     $4, %r10
        mov     %rsi, %r11                  # r11 = 8n(n-2) = 8n^2 - 16n
        imul    %rsi, %r11
        shl     $3, %r11
        sub     %r10, %r11
        mov     %rsi, %rax
        sub     $2, %rax
        mov     %rax, %r8                   # r8 = 32*floor((n-2)/4)
        shr     $2, %r8
        shl     $5, %r8
        and     $3, %rax                    # r9 = 8*((n-2)&3)
        shl     $3, %rax
        mov     %rax, %r9

        vbroadcastsd .Lone8th(%rip), %ymm15     # ymm15 = 0.125

.Ltime:
        SWEEP   %rdx, %rcx                  # B <- stencil(A)
        SWEEP   %rcx, %rdx                  # A <- stencil(B)
        dec     %rdi
        jnz     .Ltime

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

        .section .rodata
        .align  16
.Lone8th:
        .quad   0x3fc0000000000000          # 0.125 (exactly representable)
        .text

        .section .note.GNU-stack,"",@progbits
