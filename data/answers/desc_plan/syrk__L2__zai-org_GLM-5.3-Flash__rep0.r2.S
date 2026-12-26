# syrk - rank-m update of the lower triangle of C (double precision):
#     for 0 <= j <= i < n:  C[i][j] = alpha * sum_{k=0}^{m-1} A[i][k]*A[j][k] + beta*C[i][j]
# Strictly upper triangle of C is left untouched.
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
# SysV: rdi=n  rsi=m  xmm0=alpha  xmm1=beta  rdx=C  rcx=A
#
# Strategy: per row i of C, walk columns in blocks of 4 (vectorized along k with
# 4 independent ymm accumulators, one per column).  The trailing block of a row
# is processed with only r = (i+1) mod 4 accumulators/column-rows, so no A row
# beyond row i is ever read and no C element above the diagonal is written.
# m mod 4 is accumulated with SEPARATE SCALAR accumulators (xmm12..xmm15), added
# to the vectorized partial sums in the epilogue.  (Accumulating the broadcast
# k-tail into the ymm accumulators itself would be wrong: the tail product is
# identical in all four lanes, so it would be counted four times by the
# horizontal reduction, while the main loop already left unequal lane values.)
#
# Uses only plain AVX instructions (no FMA3, no AVX2, no AVX-512).

        .text
        .globl  syrk
        .type   syrk, @function

# ---- macro: reduce one 4-lane ymm accumulator + its scalar tail accumulator
#             to s, then C = alpha*s + beta*C   (scalar RMW at %r9 + off)
.macro REDUCE_STORE acc, tailacc, off
        vextractf128 $1, \acc, %xmm10
        vextractf128 $0, \acc, %xmm9
        vaddpd       %xmm10, %xmm9, %xmm9       # (a0+a2, a1+a3)
        vhaddpd      %xmm9, %xmm9, %xmm10       # lane0 = full main-loop sum
        vaddsd       \tailacc, %xmm10, %xmm10   # + scalar tail sum
        vmulsd       %xmm0, %xmm10, %xmm10      # s *= alpha
        vmovsd       \off(%r9), %xmm11
        vmulsd       %xmm1, %xmm11, %xmm11      # beta*C
        vaddsd       %xmm11, %xmm10, %xmm10     # s + beta*C
        vmovsd       %xmm10, \off(%r9)
.endm

syrk:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx              # rbx = n
        mov     %rsi, %rbp              # rbp = m
        mov     %rdx, %r12              # (temp) C base
        mov     %rcx, %r13              # r13 = A base
        mov     %r12, %r8               # r8  = C row i pointer (starts at row 0)
        mov     %r13, %r11              # r11 = A row i pointer (starts at row 0)
        mov     %rbp, %r14
        shl     $3, %r14                # r14 = 8*m  (A row stride)
        mov     %rbx, %r15
        shl     $3, %r15                # r15 = 8*n  (C row stride)
        mov     $1, %r10                # r10 = i+1 = number of active columns of row i

.LrowLoop:
        mov     %r8, %r9                # r9 = C store pointer (column j = 0)
        mov     %r13, %rdx              # rdx = A row j pointer (j = 0)
        mov     %r10, %rcx
        and     $-4, %rcx               # 4*floor((i+1)/4) full-block columns
        shl     $3, %rcx
        lea     (%r8,%rcx,1), %r12      # r12 = end of full-block C stores
.LfblkLoop:
        cmp     %r12, %r9               # more full 4-column blocks?
        jae     .LtailBlk

# ---- full 4-column block: columns j..j+3; A rows j..j+3 are all <= i ----
        lea     (%rdx,%r14), %rax       # A row j+1
        lea     (%rdx,%r14,2), %rdi     # A row j+2
        lea     (%rdi,%r14), %rcx       # A row j+3 (temp)
        push    %r9                     # save C store pointer
        mov     %rcx, %r9               # r9 = A row j+3
        vxorpd  %ymm4, %ymm4, %ymm4     # main k accumulators for columns j..j+3
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        vxorpd  %ymm12, %ymm12, %ymm12  # scalar k-tail accumulators
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        vxorpd  %ymm15, %ymm15, %ymm15
        xor     %rsi, %rsi              # rsi = byte offset 8k within a row
        mov     %rbp, %rcx
        shr     $2, %rcx                # trip count of vectorized k loop
        jz      .LkTailFull
.LkFull:
        vmovupd (%r11,%rsi), %ymm2      # A[i][k..k+3]
        vmovupd (%rdx,%rsi), %ymm8      # A[j][k..k+3]
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        vmovupd (%rax,%rsi), %ymm8      # A[j+1][k..k+3]
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm5, %ymm5
        vmovupd (%rdi,%rsi), %ymm8      # A[j+2][k..k+3]
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm6, %ymm6
        vmovupd (%r9,%rsi), %ymm8       # A[j+3][k..k+3]
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm7, %ymm7
        add     $32, %rsi
        dec     %rcx
        jnz     .LkFull
.LkTailFull:
        mov     %rbp, %rcx
        and     $3, %rcx                # m mod 4 scalar k steps
        jz      .LEpiFull
.LkTailFullL:
        vmovsd  (%r11,%rsi), %xmm3      # A[i][k]
        vmovsd  (%rdx,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8     # A[i][k]*A[j][k]
        vaddsd  %xmm8, %xmm12, %xmm12
        vmovsd  (%rax,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm13, %xmm13
        vmovsd  (%rdi,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm14, %xmm14
        vmovsd  (%r9,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm15, %xmm15   # r9 still = A row j+3 here
        add     $8, %rsi
        dec     %rcx
        jnz     .LkTailFullL
.LEpiFull:
        pop     %r9                     # restore C store pointer
        REDUCE_STORE %ymm4, %xmm12, 0
        REDUCE_STORE %ymm5, %xmm13, 8
        REDUCE_STORE %ymm6, %xmm14, 16
        REDUCE_STORE %ymm7, %xmm15, 24
        add     $32, %r9                # next 4 columns in C
        lea     (%rdx,%r14,4), %rdx     # A column rows: j += 4
        jmp     .LfblkLoop

# ---- trailing block of the row: r = (i+1) mod 4 in {1,2,3} columns ----
# Uses only the first r accumulators and the first r column-row pointers, so no
# A row beyond row i is ever read and no C element above the diagonal is
# touched.  Full vectorized k loop first, then the (m mod 4) scalar tail into
# separate scalar accumulators, then the combined update of C.
.LtailBlk:
        mov     %r10, %rax
        and     $3, %rax                # r
        jz      .LrowEnd                # no tail columns
        xor     %rsi, %rsi              # rsi = 8k byte offset
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm12, %ymm12, %ymm12
        vxorpd  %ymm13, %ymm13, %ymm13
        vxorpd  %ymm14, %ymm14, %ymm14
        cmp     $2, %rax
        ja      .Lt3
        je      .Lt2

# r == 1: single trailing column j == i (A row j == A row i)
.Lt1:
        mov     %rbp, %rcx
        shr     $2, %rcx
        jz      .LkT1
.Lk1:
        vmovupd (%r11,%rsi), %ymm2
        vmovupd (%rdx,%rsi), %ymm8
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        add     $32, %rsi
        dec     %rcx
        jnz     .Lk1
.LkT1:
        mov     %rbp, %rcx
        and     $3, %rcx
        jz      .LEpi1
.Lt1loop:
        vmovsd  (%r11,%rsi), %xmm3
        vmovsd  (%rdx,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm12, %xmm12
        add     $8, %rsi
        dec     %rcx
        jnz     .Lt1loop
.LEpi1:
        REDUCE_STORE %ymm4, %xmm12, 0
        add     $8, %r9
        jmp     .LrowEnd

# r == 2: columns j..j+1 (A rows j..j+1 <= i)
.Lt2:
        lea     (%rdx,%r14), %rax       # A row j+1
        mov     %rbp, %rcx
        shr     $2, %rcx
        jz      .LkT2
.Lk2:
        vmovupd (%r11,%rsi), %ymm2
        vmovupd (%rdx,%rsi), %ymm8
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        vmovupd (%rax,%rsi), %ymm8
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm5, %ymm5
        add     $32, %rsi
        dec     %rcx
        jnz     .Lk2
.LkT2:
        mov     %rbp, %rcx
        and     $3, %rcx
        jz      .LEpi2
.Lt2loop:
        vmovsd  (%r11,%rsi), %xmm3
        vmovsd  (%rdx,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm12, %xmm12
        vmovsd  (%rax,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm13, %xmm13
        add     $8, %rsi
        dec     %rcx
        jnz     .Lt2loop
.LEpi2:
        REDUCE_STORE %ymm4, %xmm12, 0
        REDUCE_STORE %ymm5, %xmm13, 8
        add     $16, %r9
        jmp     .LrowEnd

# r == 3: columns j..j+2 (A rows j..j+2 <= i)
.Lt3:
        lea     (%rdx,%r14), %rax       # A row j+1
        lea     (%rdx,%r14,2), %rdi     # A row j+2
        mov     %rbp, %rcx
        shr     $2, %rcx
        jz      .LkT3
.Lk3:
        vmovupd (%r11,%rsi), %ymm2
        vmovupd (%rdx,%rsi), %ymm8
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm4, %ymm4
        vmovupd (%rax,%rsi), %ymm8
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm5, %ymm5
        vmovupd (%rdi,%rsi), %ymm8
        vmulpd  %ymm2, %ymm8, %ymm8
        vaddpd  %ymm8, %ymm6, %ymm6
        add     $32, %rsi
        dec     %rcx
        jnz     .Lk3
.LkT3:
        mov     %rbp, %rcx
        and     $3, %rcx
        jz      .LEpi3
.Lt3loop:
        vmovsd  (%r11,%rsi), %xmm3
        vmovsd  (%rdx,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm12, %xmm12
        vmovsd  (%rax,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm13, %xmm13
        vmovsd  (%rdi,%rsi), %xmm8
        vmulsd  %xmm3, %xmm8, %xmm8
        vaddsd  %xmm8, %xmm14, %xmm14
        add     $8, %rsi
        dec     %rcx
        jnz     .Lt3loop
.LEpi3:
        REDUCE_STORE %ymm4, %xmm12, 0
        REDUCE_STORE %ymm5, %xmm13, 8
        REDUCE_STORE %ymm6, %xmm14, 16
        add     $24, %r9
        # fall through

.LrowEnd:
        add     %r15, %r8               # next C row
        add     %r14, %r11              # next A row
        inc     %r10                    # next row has i+2 columns
        dec     %rbx
        jnz     .LrowLoop

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk
