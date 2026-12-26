# -----------------------------------------------------------------------------
# void syrk(long n, long m, double alpha, double beta, double *C,
#           const double *A)
#
#   C[i][j] = beta*C[i][j] + alpha * ( A[i,:] . A[j,:] )   for 0 <= j <= i < n
#   Only the lower triangle of C (incl. diagonal) is modified; entries above
#   the diagonal are left untouched.
#
# C is n x n, A is n x m, both row-major.  C and A do not overlap. n,m >= 1.
#
# System V AMD64 arguments:
#     n     -> %rdi        m     -> %rsi
#     alpha -> %xmm0       beta  -> %xmm1
#     C     -> %rdx        A     -> %rcx
#
# Uses AVX / AVX2 only (no AVX-512, no FMA).  Leaf function, makes no calls.
# Works for any runtime n >= 1 and m >= 1.
# -----------------------------------------------------------------------------
        .text
        .p2align 4
        .globl  syrk
        .type   syrk, @function
syrk:
        push    %rbx
        push    %rbp
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Ldone

        mov     %rdx, %r8               # %r8 -> C, current row i
        mov     %rcx, %r9               # %r9 -> A, current row i

        vbroadcastsd %xmm0, %ymm15      # alpha in every lane
        vbroadcastsd %xmm1, %ymm14      # beta  in every lane

        mov     %rsi, %rbx
        shl     $3, %rbx                # A row stride in bytes (8*m)

        mov     %rsi, %rdx
        and     $-4, %rdx
        shl     $3, %rdx                # bytes covered by complete 4-element chunks

        # %ymm12 = tail mask: qword lane l is all-ones iff l < (m & 3),
        # so masked loads never touch memory beyond the last valid element.
        mov     %esi, %eax
        and     $3, %eax
        vmovd   %eax, %xmm13
        vpbroadcastq %xmm13, %ymm13     # (m & 3) in every qword lane
        vmovdqu .Llanes(%rip), %ymm12   # lane indices 0, 1, 2, 3
        vpcmpgtq %ymm12, %ymm13, %ymm12 # lane l: -1 iff (m&3) > l, else 0

        mov     %rdi, %r10              # rows remaining

# ============================================================================
# One row of C per iteration: columns are processed in blocks of four while
# j+3 <= i (all four output columns valid), the remaining <= 3 columns
# (normally including the diagonal) one at a time.
# ============================================================================
.Lrow:                                  # ---------------- row i ----------------
        mov     %rcx, %rbp              # A row j    (current column j)
        lea     (%rcx,%rbx), %r13       # A row j+1
        lea     (%rcx,%rbx,2), %r14     # A row j+2
        lea     (%r14,%rbx), %r15       # A row j+3   (r14 + stride!)
        mov     %r8, %r11               # %r11 -> C[i][j]

.Lblock:                                # ---- one block: columns j..j+3 ----
        cmp     %r9, %r15               # is row j+3 still within row i ?
        ja      .Lsingle                # (r15 <= r9  <=>  j+3 <= i)

        vxorpd  %ymm4,  %ymm4,  %ymm4   # dot for column j
        vxorpd  %ymm6,  %ymm6,  %ymm6   # dot for column j+1
        vxorpd  %ymm8,  %ymm8,  %ymm8   # dot for column j+2
        vxorpd  %ymm10, %ymm10, %ymm10  # dot for column j+3

        xor     %eax, %eax              # %rax = byte offset within A rows
        cmp     %rdx, %rax
        jae     .Lblock_tail0
.Lblock_k4:                             # ---- 4 k values per iteration ----
        vmovupd (%r9,%rax), %ymm0       # A[i][k .. k+3]
        vmovupd (%rbp,%rax), %ymm2      # A[j][k .. k+3]
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd (%r13,%rax), %ymm2      # A[j+1][k .. k+3]
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd (%r14,%rax), %ymm2      # A[j+2][k .. k+3]
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8
        vmovupd (%r15,%rax), %ymm2      # A[j+3][k .. k+3]
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm10, %ymm10
        add     $32, %rax
        cmp     %rdx, %rax
        jb      .Lblock_k4

.Lblock_tail0:                          # last (m & 3) k values, masked
        test    $3, %rsi
        je      .Lblock_fin
        vmaskmovpd (%r9,%rax), %ymm12, %ymm0
        vmaskmovpd (%rbp,%rax), %ymm12, %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmaskmovpd (%r13,%rax), %ymm12, %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        vmaskmovpd (%r14,%rax), %ymm12, %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8
        vmaskmovpd (%r15,%rax), %ymm12, %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm10, %ymm10

.Lblock_fin:                            # reduce + scale + store columns j..j+3
        vextractf128 $1, %ymm4, %xmm1
        vaddpd      %xmm1, %xmm4, %xmm0    # (L0+L2, L1+L3)
        vhaddpd     %xmm0, %xmm0, %xmm0    # both lanes = full dot
        vmulsd      %xmm15, %xmm0, %xmm0   # * alpha
        vmulsd      (%r11), %xmm14, %xmm1  # beta * C[i][j]
        vaddsd      %xmm1, %xmm0, %xmm0
        vmovsd      %xmm0, (%r11)

        vextractf128 $1, %ymm6, %xmm1
        vaddpd      %xmm1, %xmm6, %xmm0
        vhaddpd     %xmm0, %xmm0, %xmm0
        vmulsd      %xmm15, %xmm0, %xmm0
        vmulsd      8(%r11), %xmm14, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        vmovsd      %xmm0, 8(%r11)

        vextractf128 $1, %ymm8, %xmm1
        vaddpd      %xmm1, %xmm8, %xmm0
        vhaddpd     %xmm0, %xmm0, %xmm0
        vmulsd      %xmm15, %xmm0, %xmm0
        vmulsd      16(%r11), %xmm14, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        vmovsd      %xmm0, 16(%r11)

        vextractf128 $1, %ymm10, %xmm1
        vaddpd      %xmm1, %xmm10, %xmm0
        vhaddpd     %xmm0, %xmm0, %xmm0
        vmulsd      %xmm15, %xmm0, %xmm0
        vmulsd      24(%r11), %xmm14, %xmm1
        vaddsd      %xmm1, %xmm0, %xmm0
        vmovsd      %xmm0, 24(%r11)

        add     $32, %r11               # %r11 -> C[i][j+4]
        lea     (%rbp,%rbx,4), %rbp     # rows j..j+3  ->  rows j+4..j+7
        lea     (%r13,%rbx,4), %r13
        lea     (%r14,%rbx,4), %r14
        lea     (%r15,%rbx,4), %r15
        jmp     .Lblock

# ----------------------------------------------------------------------------
# Remaining (at most three) columns of row i, one at a time.  A column j is
# valid while its A-row pointer does not pass the pointer of row i (j <= i).
# ----------------------------------------------------------------------------
.Lsingle:
        cmp     %r9, %rbp
        ja      .Lrowdone

        vxorpd  %ymm4, %ymm4, %ymm4
        xor     %eax, %eax
        cmp     %rdx, %rax
        jae     .Lsingle_tail0
.Lsingle_k4:                            # ---- 4 k values per iteration ----
        vmovupd (%r9,%rax), %ymm0
        vmovupd (%rbp,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        add     $32, %rax
        cmp     %rdx, %rax
        jb      .Lsingle_k4

.Lsingle_tail0:                         # last (m & 3) k values, masked
        test    $3, %rsi
        je      .Lsingle_fin
        vmaskmovpd (%r9,%rax), %ymm12, %ymm0
        vmaskmovpd (%rbp,%rax), %ymm12, %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4

.Lsingle_fin:                           # reduce to one scalar
        vextractf128 $1, %ymm4, %xmm1
        vaddpd      %xmm1, %xmm4, %xmm0    # (L0+L2, L1+L3)
        vhaddpd     %xmm0, %xmm0, %xmm0    # both lanes = full dot
        vmulsd      %xmm15, %xmm0, %xmm0   # alpha * dot
        vmulsd      (%r11), %xmm14, %xmm1  # beta * C[i][j]
        vaddsd      %xmm1, %xmm0, %xmm0
        vmovsd      %xmm0, (%r11)

        add     $8, %r11                # next C column
        add     %rbx, %rbp              # next A row (= next column)
        jmp     .Lsingle

.Lrowdone:
        lea     (%r8,%rdi,8), %r8       # next row of C (+ 8*n)
        add     %rbx, %r9               # next row of A (+ 8*m)
        dec     %r10
        jnz     .Lrow

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %rbp
        pop     %rbx
        ret

        .size syrk, .-syrk

        .section .rodata
        .p2align 4
.Llanes:
        .quad   0, 1, 2, 3              # lane indices used to build the tail mask

        .section .note.GNU-stack,"",@prologue
