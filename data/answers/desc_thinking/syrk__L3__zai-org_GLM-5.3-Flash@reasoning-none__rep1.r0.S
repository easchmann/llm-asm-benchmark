# -----------------------------------------------------------------------------
# void syrk(long n, long m, double alpha, double beta, double *C,
#           const double *A)
#
#   C <- beta*C + alpha * A * A^T , lower triangle of C only (j <= i).
#   C is n x n row-major, A is n x m row-major.  Entries of C above the
#   diagonal are left untouched.
#
# System V x86-64 argument registers:
#   n = %rdi, m = %rsi, alpha = %xmm0, beta = %xmm1, C = %rdx, A = %rcx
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

        mov     %rdx, %r8               # %r8 -> current row of C
        mov     %rcx, %r9               # %r9 -> current row of A (row i)

        vbroadcastsd %xmm0, %ymm15      # alpha in every lane of %ymm15
        vbroadcastsd %xmm1, %ymm14      # beta  in every lane of %ymm14

        mov     %rsi, %rbx
        shl     $3, %rbx                # A row stride in bytes (m * 8)

        mov     %rsi, %rdx
        and     $-8, %rdx
        shl     $3, %rdx                # bytes covered by complete 8-element groups

        # %ymm12 = lane-validity mask for the (< 4) trailing elements tailored
        # to m: qword lane l is all-ones  iff  l < (m & 3).
        mov     %esi, %eax
        and     $3, %eax
        vmovd   %eax, %xmm13
        vpbroadcastq %xmm13, %ymm13     # (m & 3) in every qword lane
        vmovdqu .Llanes(%rip), %ymm12   # qword lanes: 0, 1, 2, 3
        vpcmpgtq %ymm12, %ymm13, %ymm12 # lane l: -1 iff (m&3) > l, else 0

        mov     %rdi, %r10              # rows remaining

# ----------------------------------------------------------------------------
# Row i: columns are processed in blocks of four first (all four output
# columns j..j+3 are valid since j+3 <= i), the leftover columns (up to three,
# normally including the diagonal) are done one at a time.  The "column-
# pointer" registers double as the loop conditions: a block of columns is
# allowed while the pointer of row j+3 is still not past row i.
# ----------------------------------------------------------------------------
.Lrow:
        mov     %rcx, %rbp              # column j = 0 (pointer to A row j)
        lea     (%rcx,%rbx), %r13       # A row j+1
        lea     (%rcx,%rbx,2), %r14     # A row j+2
        lea     (%r13,%rbx), %r15       # A row j+3
        mov     %r8, %r11               # %r11 -> C[i][j]

.Lblock:
        cmp     %r9, %r15               # rows j..j+3 all within row i ?
        ja      .Lsingle

        vxorpd  %ymm4, %ymm4, %ymm4     # dot(row i, row j)   accum A
        vxorpd  %ymm5, %ymm5, %ymm5     # dot(row i, row j)   accum B
        vxorpd  %ymm6, %ymm6, %ymm6     # row j+1             accum A
        vxorpd  %ymm7, %ymm7, %ymm7     # row j+1             accum B
        vxorpd  %ymm8, %ymm8, %ymm8     # row j+2             accum A
        vxorpd  %ymm9, %ymm9, %ymm9     # row j+2             accum B
        vxorpd  %ymm10, %ymm10, %ymm10  # row j+3             accum A
        vxorpd  %ymm11, %ymm11, %ymm11  # row j+3             accum B

        xor     %eax, %eax              # %rax: byte offset within the rows
        cmp     %rdx, %rax
        jae     .Lblock_left
.Lblock_pairs:                          # ---- 8 doubles per iteration ----
        vmovupd (%r9,%rax), %ymm0       # A[i][ k  .. k+3 ]
        vmovupd 32(%r9,%rax), %ymm1     # A[i][ k+4.. k+7 ]

        vmovupd (%rbp,%rax), %ymm2      # A[j]  [ k  .. k+3 ]
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd 32(%rbp,%rax), %ymm3    # A[j]  [ k+4.. k+7 ]
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm5, %ymm5

        vmovupd (%r13,%rax), %ymm2      # A[j+1]
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd 32(%r13,%rax), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm7, %ymm7

        vmovupd (%r14,%rax), %ymm2      # A[j+2]
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8
        vmovupd 32(%r14,%rax), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm9, %ymm9

        vmovupd (%r15,%rax), %ymm2      # A[j+3]
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm10, %ymm10
        vmovupd 32(%r15,%rax), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vaddpd  %ymm3, %ymm11, %ymm11

        add     $64, %rax
        cmp     %rdx, %rax
        jb      .Lblock_pairs

.Lblock_left:                           # ---- one further 4-element chunk ----
        test    $4, %rsi
        jz      .Lblock_tail
        vmovupd (%r9,%rax), %ymm0
        vmovupd (%rbp,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd (%r13,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm6, %ymm6
        vmovupd (%r14,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm8, %ymm8
        vmovupd (%r15,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm10, %ymm10
        add     $32, %rax

.Lblock_tail:                           # ---- final (m & 3) elements, masked ----
        test    $3, %rsi
        jz      .Lblock_hsum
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

.Lblock_hsum:                           # merge the two accumulators per lane
        vaddpd  %ymm5, %ymm4, %ymm4
        vaddpd  %ymm7, %ymm6, %ymm6
        vaddpd  %ymm9, %ymm8, %ymm8
        vaddpd  %ymm11, %ymm10, %ymm10

        vmulpd  %ymm15, %ymm4, %ymm4    # alpha * dot
        vmovupd (%r11), %ymm5           # C[i][j .. j+3]
        vmulpd  %ymm14, %ymm5, %ymm5    # beta * C
        vaddpd  %ymm5, %ymm4, %ymm4
        vmovupd %ymm4, (%r11)           # store (all four columns are <= i)

        add     $32, %r11               # advance to the next block of columns
        lea     (%rbp,%rbx,4), %rbp
        lea     (%r13,%rbx,4), %r13
        lea     (%r14,%rbx,4), %r14
        lea     (%r15,%rbx,4), %r15
        jmp     .Lblock

# ----------------------------------------------------------------------------
# Remaining (at most three) columns of row i, one at a time.
# ----------------------------------------------------------------------------
.Lsingle:
        cmp     %r9, %rbp               # column j <= i still ?
        ja      .Lrowdone

        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        xor     %eax, %eax
        cmp     %rdx, %rax
        jae     .Lsingle_left
.Lsingle_pairs:                         # ---- 8 doubles per iteration ----
        vmovupd (%r9,%rax), %ymm0
        vmovupd 32(%r9,%rax), %ymm1
        vmovupd (%rbp,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        vmovupd 32(%rbp,%rax), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm5, %ymm5
        add     $64, %rax
        cmp     %rdx, %rax
        jb      .Lsingle_pairs

.Lsingle_left:
        test    $4, %rsi
        jz      .Lsingle_tail
        vmovupd (%r9,%rax), %ymm0
        vmovupd (%rbp,%rax), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4
        add     $32, %rax

.Lsingle_tail:
        test    $3, %rsi
        jz      .Lsingle_reduce
        vmaskmovpd (%r9,%rax), %ymm12, %ymm0
        vmaskmovpd (%rbp,%rax), %ymm12, %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm4, %ymm4

.Lsingle_reduce:                        # four partial sums -> one scalar
        vaddpd  %ymm5, %ymm4, %ymm4
        vextractf128 $1, %ymm4, %xmm1
        vaddpd  %xmm4, %xmm1, %xmm0     # (L0+L2, L1+L3)
        vunpckhpd %xmm0, %xmm0, %xmm1   # duplicate the high half
        vaddsd  %xmm0, %xmm1, %xmm1     # grand total
        vmulsd  %xmm15, %xmm1, %xmm1    # alpha * dot
        vmulsd  (%r11), %xmm14, %xmm0   # beta * C[i][j]
        vaddsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r11)

        add     $8, %r11
        add     %rbx, %rbp              # next column
        jmp     .Lsingle

.Lrowdone:
        lea     (%r8,%rdi,8), %r8       # next row of C
        add     %rbx, %r9               # next row of A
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
        .p2align 5
.Llanes:
        .quad   0, 1, 2, 3              # lane indices used to build the tail mask

        .section .note.GNU-stack,"",@prologue
